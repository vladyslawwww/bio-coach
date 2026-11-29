public import BioCoachDomain
public import Foundation

/// Platform-independent mirror of `EKEventAvailability` for deterministic mapping and testing.
public enum EventKitAvailability: String, Equatable, Sendable {
    case notSupported
    case busy
    case free
    case tentative
    case unavailable
}

/// Platform-independent mirror of `EKEventStatus` for deterministic mapping and testing.
public enum EventKitEventStatus: String, Equatable, Sendable {
    case none
    case confirmed
    case tentative
    case canceled
}

/// Raw EventKit event record passed across `EventKitStoreAdapterProtocol` before production
/// availability, status, validation, and range filtering.
public struct EventKitRawEvent: Equatable, Sendable {
    public let id: String
    public let calendarId: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let isAllDay: Bool
    public let availability: EventKitAvailability
    public let status: EventKitEventStatus

    public init(
        id: String,
        calendarId: String,
        title: String = "Busy",
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false,
        availability: EventKitAvailability = .busy,
        status: EventKitEventStatus = .confirmed
    ) {
        self.id = id
        self.calendarId = calendarId
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.availability = availability
        self.status = status
    }
}

/// Read-only EventKit store seam enabling deterministic adapter testing without touching live calendars.
public protocol EventKitStoreAdapterProtocol: Sendable {
    func authorizationStatus() async -> CalendarPermissionStatus
    func requestFullAccess() async throws -> Bool
    func fetchCalendars() async -> [CalendarSourceInfo]
    func fetchEvents(
        calendarIds: Set<String>,
        startDate: Date,
        endDate: Date
    ) async -> [EventKitRawEvent]
}
