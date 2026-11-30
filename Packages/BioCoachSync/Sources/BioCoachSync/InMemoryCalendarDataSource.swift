public import BioCoachDomain
public import Foundation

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
    private var explicitlyDeletedEvents: [String: (calendarId: String, planID: UUID)] = [:]
    private var nextEventNumber = 0
    private var shouldThrowError: Bool
    private var shouldThrowEventFetchError = false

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

    public func moveOwnedEventExternally(eventId: String, startDate: Date, endDate: Date) {
        guard var event = ownedEvents[eventId] else { return }
        event.startDate = startDate
        event.endDate = max(startDate, endDate)
        ownedEvents[eventId] = event
    }

    public func setShouldThrowError(_ flag: Bool) {
        shouldThrowError = flag
    }

    public func setEventFetchShouldThrowError(_ flag: Bool) {
        shouldThrowEventFetchError = flag
    }

    public func externallyDeleteOwnedEvent(eventId: String, planID: UUID) {
        guard
            let event = ownedEvents.removeValue(forKey: eventId),
            event.notes == "\(PlannedActivityBlock.bioCoachOwnershipPrefix)\(planID.uuidString)"
        else { return }
        explicitlyDeletedEvents[eventId] = (event.calendarId, planID)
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
        guard status == .authorized else { throw CalendarSyncError.permissionDenied }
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
        guard status == .authorized else { throw CalendarSyncError.permissionDenied }
        return busyWindows.filter { window in
            calendarIds.contains(window.calendarId) &&
                window.endDate >= startDate &&
                window.startDate <= endDate
        }
    }

    public func fetchLinkedEvent(
        eventId: String,
        calendarId: String,
        planID: UUID
    ) async throws -> CalendarLinkedEventLookup {
        if shouldThrowError || shouldThrowEventFetchError {
            throw CalendarSyncError.eventFetchFailed("Simulated event fetch failure")
        }
        guard status == .authorized else { throw CalendarSyncError.permissionDenied }
        let expectedTag = "\(PlannedActivityBlock.bioCoachOwnershipPrefix)\(planID.uuidString)"
        if
            let deleted = explicitlyDeletedEvents[eventId],
            deleted.calendarId == calendarId, deleted.planID == planID
        {
            return .explicitlyDeleted
        }
        guard
            let stored = ownedEvents[eventId], stored.calendarId == calendarId,
            stored.notes == expectedTag else { return .indeterminate }
        return .present(CalendarBusyWindow(
            id: stored.id,
            calendarId: stored.calendarId,
            title: stored.title,
            startDate: stored.startDate,
            endDate: stored.endDate
        ))
    }

    public func saveOwnedEvent(
        for plan: PlannedActivityBlock,
        inCalendarId calendarId: String
    ) async throws -> String {
        try ensureWritableReady()
        guard let target = calendars.first(where: { $0.id == calendarId }) else {
            throw CalendarSyncError.calendarNotFound
        }
        guard target.allowsContentModifications else { throw CalendarSyncError.calendarReadOnly }
        if let existing = ownedEvents.values.first(where: {
            $0.calendarId == calendarId && $0.notes == plan.ownershipTag
        }) {
            return existing.id
        }
        nextEventNumber += 1
        let eventId = "biocoach-ev-\(nextEventNumber)"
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
        try ensureWritableReady()
        guard
            let eventId = plan.calendarEventId,
            var existing = ownedEvents[eventId],
            existing.notes == plan.ownershipTag
        else {
            throw CalendarSyncError.unownedEvent
        }
        existing.title = plan.calendarEventTitle
        existing.startDate = plan.startDate
        existing.endDate = plan.endDate
        ownedEvents[eventId] = existing
    }

    public func deleteOwnedEvent(eventId: String, planId: UUID) async throws {
        try ensureWritableReady()
        let expectedTag = "\(PlannedActivityBlock.bioCoachOwnershipPrefix)\(planId.uuidString)"
        guard let existing = ownedEvents[eventId], existing.notes == expectedTag else {
            throw CalendarSyncError.unownedEvent
        }
        ownedEvents.removeValue(forKey: eventId)
    }

    private func ensureWritableReady() throws {
        if shouldThrowError {
            throw CalendarSyncError.eventWriteFailed("Simulated write failure")
        }
        guard status == .authorized else { throw CalendarSyncError.permissionDenied }
    }
}
