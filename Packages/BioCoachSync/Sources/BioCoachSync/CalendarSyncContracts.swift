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
    case calendarNotWritable
    case eventIdentifierMissing
    case alreadyExported
    case invalidEventDuration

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
        case .calendarNotWritable:
            "Choose a writable calendar."
        case .eventIdentifierMissing:
            "Calendar could not identify the saved event."
        case .alreadyExported:
            "This plan is already on the calendar."
        case .invalidEventDuration:
            "Choose an end time after the start time."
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

/// The calendar write surface accepts only Bio-Coach activity blocks.
public protocol CalendarEventExporting: Sendable {
    func createExport(_ plan: PlannedActivityBlock, calendarID: String) async throws -> String
}

/// Deterministic in-memory calendar fake for tests, offline mode, and DEBUG scenarios.
public actor InMemoryCalendarDataSource: CalendarDataSourceProtocol {
    private var status: CalendarPermissionStatus
    private var calendars: [CalendarSourceInfo]
    private var busyWindows: [CalendarBusyWindow]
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
}
