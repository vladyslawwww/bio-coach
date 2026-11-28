public import Foundation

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
    ) {
        self.id = id
        self.calendarId = calendarId
        self.title = title
        self.startDate = startDate
        self.endDate = max(startDate, endDate)
        self.isAllDay = isAllDay
    }

    public var durationMinutes: Int {
        Int(max(0, endDate.timeIntervalSince(startDate) / 60.0))
    }
}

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
    ) {
        self.id = id
        self.activityKind = activityKind
        self.startDate = startDate
        self.endDate = max(startDate, endDate)
        self.calendarEventId = calendarEventId
        self.createdAt = createdAt
    }

    public var durationMinutes: Int {
        Int(max(0, endDate.timeIntervalSince(startDate) / 60.0))
    }
}

/// Free interval between busy windows.
public struct CalendarTimeInterval: Codable, Equatable, Sendable {
    public let startDate: Date
    public let endDate: Date

    public init(startDate: Date, endDate: Date) {
        self.startDate = startDate
        self.endDate = max(startDate, endDate)
    }

    public var durationMinutes: Int {
        Int(max(0, endDate.timeIntervalSince(startDate) / 60.0))
    }
}

/// Planning constraints and preferences for finding activity windows.
public struct CalendarPlanRequest: Codable, Equatable, Sendable {
    public let targetDate: Date
    public let timeZoneIdentifier: String
    public let dayStartHour24: Double
    public let dayEndHour24: Double
    public let sleepWindDownHour24: Double
    public let preferredGymDurationMinutes: Int
    public let preferredWalkDurationMinutes: Int
    public let bufferMinutes: Int
    public let allowMVSFallback: Bool

    public init(
        targetDate: Date,
        timeZoneIdentifier: String = "UTC",
        dayStartHour24: Double = 7.0,
        dayEndHour24: Double = 21.0,
        sleepWindDownHour24: Double = 22.0,
        preferredGymDurationMinutes: Int = 60,
        preferredWalkDurationMinutes: Int = 30,
        bufferMinutes: Int = 15,
        allowMVSFallback: Bool = true
    ) {
        self.targetDate = targetDate
        self.timeZoneIdentifier = timeZoneIdentifier
        self.dayStartHour24 = dayStartHour24
        self.dayEndHour24 = dayEndHour24
        self.sleepWindDownHour24 = sleepWindDownHour24
        self.preferredGymDurationMinutes = max(15, preferredGymDurationMinutes)
        self.preferredWalkDurationMinutes = max(10, preferredWalkDurationMinutes)
        self.bufferMinutes = max(0, bufferMinutes)
        self.allowMVSFallback = allowMVSFallback
    }
}

/// Recommendation outcome for an activity slot.
public enum CalendarSlotRecommendation: Codable, Equatable, Sendable {
    case slot(PlannedActivityBlock)
    case mvsFallback(block: PlannedActivityBlock, explanation: String)
    case noFit(reason: String)

    public var block: PlannedActivityBlock? {
        switch self {
        case let .slot(block), let .mvsFallback(block, _):
            block
        case .noFit:
            nil
        }
    }

    public var isRecommended: Bool {
        switch self {
        case .slot, .mvsFallback:
            true
        case .noFit:
            false
        }
    }
}

/// Combined day planning result containing recommendations and free intervals.
public struct CalendarDayPlanResult: Codable, Equatable, Sendable {
    public let gymRecommendation: CalendarSlotRecommendation
    public let walkRecommendation: CalendarSlotRecommendation
    public let freeIntervals: [CalendarTimeInterval]

    public init(
        gymRecommendation: CalendarSlotRecommendation,
        walkRecommendation: CalendarSlotRecommendation,
        freeIntervals: [CalendarTimeInterval]
    ) {
        self.gymRecommendation = gymRecommendation
        self.walkRecommendation = walkRecommendation
        self.freeIntervals = freeIntervals
    }
}
