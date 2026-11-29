public import Foundation

/// Category of planned activity for calendar scheduling.
public enum PlannedActivityKind: String, Codable, Equatable, Sendable, CaseIterable {
    case gym
    case walk
    case minimumViableSession
}

/// A scheduled block of activity placed into a calendar day.
public struct PlannedActivityBlock: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let activityKind: PlannedActivityKind
    public let startDate: Date
    public let endDate: Date
    public let calendarEventId: String?
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        activityKind: PlannedActivityKind,
        startDate: Date,
        endDate: Date,
        calendarEventId: String? = nil,
        createdAt: Date = Date(timeIntervalSince1970: 0)
    ) throws {
        guard endDate > startDate else {
            throw CalendarValidationError.invalidTimeRange(field: "plannedBlock")
        }
        if activityKind == .minimumViableSession {
            let expectedSeconds = Double(CalendarPlanRequest.minimumViableSessionMinutes) * 60.0
            let actualSeconds = endDate.timeIntervalSince(startDate)
            guard actualSeconds.isFinite, abs(actualSeconds - expectedSeconds) <= 0.001 else {
                throw CalendarValidationError.outOfBoundsDuration(
                    field: "minimumViableSession",
                    value: CalendarTimeInterval.safeMinutes(from: startDate, to: endDate),
                    min: CalendarPlanRequest.minimumViableSessionMinutes,
                    max: CalendarPlanRequest.minimumViableSessionMinutes
                )
            }
        }
        self.id = id
        self.activityKind = activityKind
        self.startDate = startDate
        self.endDate = endDate
        self.calendarEventId = calendarEventId
        self.createdAt = createdAt
    }

    package init(
        validatedId: UUID,
        activityKind: PlannedActivityKind,
        startDate: Date,
        endDate: Date,
        calendarEventId: String? = nil,
        createdAt: Date = Date(timeIntervalSince1970: 0)
    ) {
        id = validatedId
        self.activityKind = activityKind
        self.startDate = startDate
        self.endDate = endDate
        self.calendarEventId = calendarEventId
        self.createdAt = createdAt
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: container.decode(UUID.self, forKey: .id),
            activityKind: container.decode(PlannedActivityKind.self, forKey: .activityKind),
            startDate: container.decode(Date.self, forKey: .startDate),
            endDate: container.decode(Date.self, forKey: .endDate),
            calendarEventId: container.decodeIfPresent(String.self, forKey: .calendarEventId),
            createdAt: container.decode(Date.self, forKey: .createdAt)
        )
    }

    public var durationMinutes: Int {
        CalendarTimeInterval.safeMinutes(from: startDate, to: endDate)
    }

    /// Half-open overlap check (`[startDate, endDate)`). Adjacent blocks touching at an endpoint do not
    /// overlap.
    public func overlaps(_ other: Self) -> Bool {
        startDate < other.endDate && other.startDate < endDate
    }
}

/// Free or occupied interval between calendar timestamps.
public struct CalendarTimeInterval: Codable, Equatable, Sendable {
    public let startDate: Date
    public let endDate: Date

    public init(startDate: Date, endDate: Date) throws {
        guard endDate >= startDate else {
            throw CalendarValidationError.invalidTimeRange(field: "timeInterval")
        }
        self.startDate = startDate
        self.endDate = endDate
    }

    package init(validatedStartDate: Date, validatedEndDate: Date) {
        startDate = validatedStartDate
        endDate = validatedEndDate
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            startDate: container.decode(Date.self, forKey: .startDate),
            endDate: container.decode(Date.self, forKey: .endDate)
        )
    }

    public var durationMinutes: Int {
        Self.safeMinutes(from: startDate, to: endDate)
    }

    public static func safeMinutes(from startDate: Date, to endDate: Date) -> Int {
        let interval = endDate.timeIntervalSince(startDate)
        guard interval.isFinite, interval > 0 else {
            return 0
        }
        let minutes = interval / 60.0
        if minutes >= Double(Int.max) {
            return Int.max
        }
        return Int(minutes)
    }
}
