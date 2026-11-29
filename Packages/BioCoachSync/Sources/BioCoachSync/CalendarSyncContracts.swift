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
        }
    }
}

/// Canonical half-open `[startDate, endDate)` busy-window matching rule shared by
/// `EventKitCalendarDataSource` and `InMemoryCalendarDataSource`.
public enum CalendarEventQueryMatcher {
    public static func matches(
        window: CalendarBusyWindow,
        calendarIds: Set<String>,
        startDate: Date,
        endDate: Date
    ) -> Bool {
        guard calendarIds.contains(window.calendarId), endDate > startDate else {
            return false
        }
        if window.endDate == window.startDate {
            return window.startDate >= startDate && window.startDate < endDate
        }
        return window.endDate > startDate && window.startDate < endDate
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

/// Deterministic in-memory calendar fake for tests, offline mode, and DEBUG scenarios.
public actor InMemoryCalendarDataSource: CalendarDataSourceProtocol {
    private var status: CalendarPermissionStatus
    private var grantAccessOnRequest: Bool
    private var calendars: [CalendarSourceInfo]
    private var busyWindows: [CalendarBusyWindow]
    private var alwaysFail: Bool
    private var remainingFailures: Int

    public init(
        status: CalendarPermissionStatus = .authorized,
        grantAccessOnRequest: Bool = true,
        calendars: [CalendarSourceInfo] = [],
        busyWindows: [CalendarBusyWindow] = [],
        shouldThrowError: Bool = false,
        remainingFailures: Int? = nil
    ) {
        self.status = status
        self.grantAccessOnRequest = grantAccessOnRequest
        self.calendars = calendars
        self.busyWindows = busyWindows
        if let remainingFailures {
            alwaysFail = false
            self.remainingFailures = max(0, remainingFailures)
        } else {
            alwaysFail = shouldThrowError
            self.remainingFailures = 0
        }
    }

    public func setStatus(_ newStatus: CalendarPermissionStatus) {
        status = newStatus
    }

    public func setGrantAccessOnRequest(_ grant: Bool) {
        grantAccessOnRequest = grant
    }

    public func setCalendars(_ newCalendars: [CalendarSourceInfo]) {
        calendars = newCalendars
    }

    public func setBusyWindows(_ newWindows: [CalendarBusyWindow]) {
        busyWindows = newWindows
    }

    public func setShouldThrowError(_ flag: Bool) {
        alwaysFail = flag
        remainingFailures = 0
    }

    public func setRemainingFailures(_ count: Int) {
        alwaysFail = false
        remainingFailures = max(0, count)
    }

    public func permissionStatus() async -> CalendarPermissionStatus {
        status
    }

    public func requestAccess() async throws -> Bool {
        if consumeFailure() {
            throw CalendarSyncError.accessRequestFailed("Calendar access request failed")
        }
        if status == .notDetermined {
            status = grantAccessOnRequest ? .authorized : .denied
        }
        return status == .authorized
    }

    public func fetchCalendars() async throws -> [CalendarSourceInfo] {
        if consumeFailure() {
            throw CalendarSyncError.calendarFetchFailed("Calendar list unavailable")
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
        if consumeFailure() {
            throw CalendarSyncError.eventFetchFailed("Calendar events unavailable")
        }
        guard status == .authorized else {
            throw CalendarSyncError.permissionDenied
        }
        guard !calendarIds.isEmpty else {
            return []
        }
        return busyWindows.filter { window in
            CalendarEventQueryMatcher.matches(
                window: window,
                calendarIds: calendarIds,
                startDate: startDate,
                endDate: endDate
            )
        }
    }

    private func consumeFailure() -> Bool {
        if alwaysFail {
            return true
        }
        guard remainingFailures > 0 else {
            return false
        }
        remainingFailures -= 1
        return true
    }
}
