public import Foundation

/// Typed validation errors for calendar planning domain invariants.
public enum CalendarValidationError: Error, LocalizedError, Equatable, Sendable {
    case invalidTimeRange(field: String)
    case invalidPlanningHours(dayStartHour24: Double, dayEndHour24: Double)
    case invalidWindDownHour(Double)
    case invalidTimeZone(String)
    case outOfBoundsDuration(field: String, value: Int, min: Int, max: Int)

    public var errorDescription: String? {
        switch self {
        case let .invalidTimeRange(field):
            "Invalid time range for \(field): end time must not precede start time."
        case let .invalidPlanningHours(start, end):
            "Invalid planning hours (\(start) to \(end)): hours must be within 0...24 with start before end."
        case let .invalidWindDownHour(hour):
            "Invalid sleep wind-down hour (\(hour)): must be finite and within 0...24."
        case let .invalidTimeZone(identifier):
            "Unknown time zone identifier: \(identifier)."
        case let .outOfBoundsDuration(field, value, min, max):
            "\(field) value \(value) is outside allowed range \(min)...\(max)."
        }
    }
}

/// Metadata identifying an external calendar source.
public struct CalendarSourceInfo: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let accountName: String?
    public let colorHex: String?
    public let allowsContentModifications: Bool

    public init(
        id: String,
        title: String,
        accountName: String? = nil,
        colorHex: String? = nil,
        allowsContentModifications: Bool = true
    ) {
        self.id = id
        self.title = title
        self.accountName = accountName
        self.colorHex = colorHex
        self.allowsContentModifications = allowsContentModifications
    }
}

/// A busy time interval from an external calendar.
public struct CalendarBusyWindow: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let calendarId: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let isAllDay: Bool

    public init(
        id: String,
        calendarId: String,
        title: String = "Busy",
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false
    ) throws {
        guard endDate >= startDate else {
            throw CalendarValidationError.invalidTimeRange(field: "busyWindow")
        }
        self.id = id
        self.calendarId = calendarId
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: container.decode(String.self, forKey: .id),
            calendarId: container.decode(String.self, forKey: .calendarId),
            title: container.decode(String.self, forKey: .title),
            startDate: container.decode(Date.self, forKey: .startDate),
            endDate: container.decode(Date.self, forKey: .endDate),
            isAllDay: container.decode(Bool.self, forKey: .isAllDay)
        )
    }

    public var durationMinutes: Int {
        CalendarTimeInterval.safeMinutes(from: startDate, to: endDate)
    }
}
