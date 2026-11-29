public import BioCoachDomain
public import Foundation

/// Authorization state for reading calendar events.
public enum CalendarPermissionStatus: String, Codable, Equatable, Sendable {
    case notDetermined
    case restricted
    case denied
    case authorized
}

/// Errors originating from calendar data source interactions.
public enum CalendarSyncError: Error, LocalizedError, Equatable, Sendable {
    case permissionDenied
    case accessRequestFailed(String)
    case calendarFetchFailed(String)
    case eventFetchFailed(String)
    case calendarNotFound
    case calendarReadOnly
    case unownedEvent
    case eventWriteFailed(String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            "Calendar access was denied or restricted."
        case let .accessRequestFailed(msg):
            "Failed to request calendar access: \(msg)"
        case let .calendarFetchFailed(msg):
            "Failed to fetch calendars: \(msg)"
        case let .eventFetchFailed(msg):
            "Failed to fetch calendar events: \(msg)"
        case .calendarNotFound:
            "Selected target calendar was not found."
        case .calendarReadOnly:
            "Selected calendar is read-only. Pick a writable calendar."
        case .unownedEvent:
            "Bio-Coach only modifies or removes events it created."
        case let .eventWriteFailed(msg):
            "Failed to save calendar event: \(msg)"
        }
    }
}

/// Protocol boundary for calendar data providers allowing pure in-memory testing without EventKit.
public protocol CalendarDataSourceProtocol: Sendable {
    func permissionStatus() async -> CalendarPermissionStatus
    func requestAccess() async throws -> Bool
    func fetchCalendars() async throws -> [CalendarSourceInfo]
    func fetchBusyWindows(
        calendarIds: Set<String>,
        startDate: Date,
        endDate: Date
    ) async throws -> [CalendarBusyWindow]
}

/// Writable seam restricted strictly to Bio-Coach-owned calendar blocks.
public protocol CalendarEventWriterProtocol: Sendable {
    func saveOwnedEvent(for plan: PlannedActivityBlock, inCalendarId calendarId: String) async throws
        -> String
    func updateOwnedEvent(for plan: PlannedActivityBlock) async throws
    func deleteOwnedEvent(eventId: String, planId: UUID) async throws
}

/// Deterministic in-memory calendar fake for tests, offline mode, and DEBUG scenarios.
public actor InMemoryCalendarDataSource: CalendarDataSourceProtocol, CalendarEventWriterProtocol {
    private struct StoredEvent {
        let id: String
        let calendarId: String
        var title: String
        var startDate: Date
        var endDate: Date
        let notes: String
    }

    private var status: CalendarPermissionStatus
    private var calendars: [CalendarSourceInfo]
    private var busyWindows: [CalendarBusyWindow]
    private var ownedEvents: [String: StoredEvent] = [:]
    private var shouldThrowError: Bool

    public init(
        status: CalendarPermissionStatus = .authorized,
        calendars: [CalendarSourceInfo] = [],
        busyWindows: [CalendarBusyWindow] = [],
        shouldThrowError: Bool = false
    ) {
        self.status = status
        self.calendars = calendars
        self.busyWindows = busyWindows
        self.shouldThrowError = shouldThrowError
    }

    public func setStatus(_ newStatus: CalendarPermissionStatus) {
        status = newStatus
    }

    public func setCalendars(_ newCalendars: [CalendarSourceInfo]) {
        calendars = newCalendars
    }

    public func setBusyWindows(_ newWindows: [CalendarBusyWindow]) {
        busyWindows = newWindows
    }

    public func setShouldThrowError(_ flag: Bool) {
        shouldThrowError = flag
    }

    public func ownedEventCount() -> Int {
        ownedEvents.count
    }

    public func eventNotes(for eventId: String) -> String? {
        ownedEvents[eventId]?.notes
    }

    public func eventWindow(for eventId: String) -> CalendarBusyWindow? {
        guard let stored = ownedEvents[eventId] else { return nil }
        return CalendarBusyWindow(
            id: stored.id,
            calendarId: stored.calendarId,
            title: stored.title,
            startDate: stored.startDate,
            endDate: stored.endDate
        )
    }

    public func permissionStatus() async -> CalendarPermissionStatus {
        status
    }

    public func requestAccess() async throws -> Bool {
        if shouldThrowError {
            throw CalendarSyncError.accessRequestFailed("Simulated access failure")
        }
        if status == .notDetermined {
            status = .authorized
            return true
        }
        return status == .authorized
    }

    public func fetchCalendars() async throws -> [CalendarSourceInfo] {
        if shouldThrowError {
            throw CalendarSyncError.calendarFetchFailed("Simulated calendar fetch failure")
        }
        guard status == .authorized else {
            throw CalendarSyncError.permissionDenied
        }
        return calendars
    }

    public func fetchBusyWindows(
        calendarIds: Set<String>,
        startDate: Date,
        endDate: Date
    ) async throws -> [CalendarBusyWindow] {
        if shouldThrowError {
            throw CalendarSyncError.eventFetchFailed("Simulated event fetch failure")
        }
        guard status == .authorized else {
            throw CalendarSyncError.permissionDenied
        }
        return busyWindows.filter { window in
            calendarIds.contains(window.calendarId) &&
                window.endDate >= startDate &&
                window.startDate <= endDate
        }
    }

    public func saveOwnedEvent(
        for plan: PlannedActivityBlock,
        inCalendarId calendarId: String
    ) async throws -> String {
        if shouldThrowError {
            throw CalendarSyncError.eventWriteFailed("Simulated write failure")
        }
        guard status == .authorized else { throw CalendarSyncError.permissionDenied }
        guard let target = calendars.first(where: { $0.id == calendarId }) else {
            throw CalendarSyncError.calendarNotFound
        }
        guard target.allowsContentModifications else { throw CalendarSyncError.calendarReadOnly }
        let eventId = "biocoach-ev-\(plan.id.uuidString)"
        ownedEvents[eventId] = StoredEvent(
            id: eventId,
            calendarId: calendarId,
            title: plan.calendarEventTitle,
            startDate: plan.startDate,
            endDate: plan.endDate,
            notes: plan.ownershipTag
        )
        return eventId
    }

    public func updateOwnedEvent(for plan: PlannedActivityBlock) async throws {
        if shouldThrowError {
            throw CalendarSyncError.eventWriteFailed("Simulated update failure")
        }
        guard status == .authorized else { throw CalendarSyncError.permissionDenied }
        guard
            let eventId = plan.calendarEventId,
            var existing = ownedEvents[eventId],
            existing.notes.contains(plan.ownershipTag)
        else {
            throw CalendarSyncError.unownedEvent
        }
        existing.title = plan.calendarEventTitle
        existing.startDate = plan.startDate
        existing.endDate = plan.endDate
        ownedEvents[eventId] = existing
    }

    public func deleteOwnedEvent(eventId: String, planId: UUID) async throws {
        if shouldThrowError {
            throw CalendarSyncError.eventWriteFailed("Simulated delete failure")
        }
        guard status == .authorized else { throw CalendarSyncError.permissionDenied }
        let expectedTag = "\(PlannedActivityBlock.bioCoachOwnershipPrefix)\(planId.uuidString)"
        guard let existing = ownedEvents[eventId], existing.notes.contains(expectedTag) else {
            throw CalendarSyncError.unownedEvent
        }
        ownedEvents.removeValue(forKey: eventId)
    }
}
