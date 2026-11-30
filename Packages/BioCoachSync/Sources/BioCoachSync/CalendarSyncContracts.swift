public import BioCoachDomain
public import Foundation

/// Authorization state for reading calendar events.
public enum CalendarPermissionStatus: String, Codable, Equatable, Sendable {
    case notDetermined
    case restricted
    case denied
    case authorized
}

/// Result of checking the event linked to a saved plan using its identifier and ownership marker.
public enum CalendarLinkedEventLookup: Equatable, Sendable {
    case located(CalendarBusyWindow, eventId: String, calendarId: String)
    case explicitlyDeleted
    case notFoundOnAccessibleCalendar
    case calendarUnavailable
    case indeterminate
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
    func fetchLinkedEvent(
        eventId: String,
        calendarId: String,
        planID: UUID,
        planStartDate: Date,
        planEndDate: Date
    ) async throws -> CalendarLinkedEventLookup
}

/// Writable seam restricted strictly to Bio-Coach-owned calendar blocks.
public protocol CalendarEventWriterProtocol: Sendable {
    func saveOwnedEvent(
        for plan: PlannedActivityBlock,
        inCalendarId calendarId: String
    ) async throws -> String
    func updateOwnedEvent(for plan: PlannedActivityBlock) async throws
    func deleteOwnedEvent(eventId: String, planId: UUID) async throws
}
