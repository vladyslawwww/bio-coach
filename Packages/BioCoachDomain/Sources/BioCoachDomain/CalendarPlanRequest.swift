public import Foundation

/// Planning constraints and preferences for finding activity windows.
public struct CalendarPlanRequest: Codable, Equatable, Sendable {
    public static let minGymDurationMinutes = 15
    public static let maxGymDurationMinutes = 240
    public static let minWalkDurationMinutes = 10
    public static let maxWalkDurationMinutes = 240
    public static let minBufferMinutes = 0
    public static let maxBufferMinutes = 180
    public static let minimumViableSessionMinutes = 15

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
    ) throws {
        try Self.validateScheduleWindow(
            timeZoneIdentifier: timeZoneIdentifier,
            dayStartHour24: dayStartHour24,
            dayEndHour24: dayEndHour24,
            sleepWindDownHour24: sleepWindDownHour24
        )
        try Self.validateDurations(
            gymMinutes: preferredGymDurationMinutes,
            walkMinutes: preferredWalkDurationMinutes,
            bufferMinutes: bufferMinutes
        )
        self.targetDate = targetDate
        self.timeZoneIdentifier = timeZoneIdentifier
        self.dayStartHour24 = dayStartHour24
        self.dayEndHour24 = dayEndHour24
        self.sleepWindDownHour24 = sleepWindDownHour24
        self.preferredGymDurationMinutes = preferredGymDurationMinutes
        self.preferredWalkDurationMinutes = preferredWalkDurationMinutes
        self.bufferMinutes = bufferMinutes
        self.allowMVSFallback = allowMVSFallback
    }

    /// Guaranteed-valid UTC fallback request for callers that cannot propagate validation errors.
    public static func utcDefault(on targetDate: Date) -> Self {
        Self(validatedUTCTargetDate: targetDate)
    }

    private init(validatedUTCTargetDate targetDate: Date) {
        self.targetDate = targetDate
        timeZoneIdentifier = "UTC"
        dayStartHour24 = 7.0
        dayEndHour24 = 21.0
        sleepWindDownHour24 = 22.0
        preferredGymDurationMinutes = 60
        preferredWalkDurationMinutes = 30
        bufferMinutes = 15
        allowMVSFallback = true
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let targetDate = try container.decode(Date.self, forKey: .targetDate)
        let timeZoneIdentifier = try container.decode(String.self, forKey: .timeZoneIdentifier)
        let dayStartHour24 = try container.decode(Double.self, forKey: .dayStartHour24)
        let dayEndHour24 = try container.decode(Double.self, forKey: .dayEndHour24)
        let sleepWindDownHour24 = try container.decode(Double.self, forKey: .sleepWindDownHour24)
        let preferredGymDurationMinutes = try container.decode(Int.self, forKey: .preferredGymDurationMinutes)
        let preferredWalkDurationMinutes = try container.decode(
            Int.self,
            forKey: .preferredWalkDurationMinutes
        )
        let bufferMinutes = try container.decode(Int.self, forKey: .bufferMinutes)
        let allowMVSFallback = try container.decode(Bool.self, forKey: .allowMVSFallback)
        try self.init(
            targetDate: targetDate,
            timeZoneIdentifier: timeZoneIdentifier,
            dayStartHour24: dayStartHour24,
            dayEndHour24: dayEndHour24,
            sleepWindDownHour24: sleepWindDownHour24,
            preferredGymDurationMinutes: preferredGymDurationMinutes,
            preferredWalkDurationMinutes: preferredWalkDurationMinutes,
            bufferMinutes: bufferMinutes,
            allowMVSFallback: allowMVSFallback
        )
    }

    private static func validateScheduleWindow(
        timeZoneIdentifier: String,
        dayStartHour24: Double,
        dayEndHour24: Double,
        sleepWindDownHour24: Double
    ) throws {
        guard TimeZone(identifier: timeZoneIdentifier) != nil else {
            throw CalendarValidationError.invalidTimeZone(timeZoneIdentifier)
        }
        guard
            dayStartHour24.isFinite,
            dayEndHour24.isFinite,
            dayStartHour24 >= 0.0,
            dayEndHour24 <= 24.0,
            dayStartHour24 < dayEndHour24
        else {
            throw CalendarValidationError.invalidPlanningHours(
                dayStartHour24: dayStartHour24,
                dayEndHour24: dayEndHour24
            )
        }
        guard
            sleepWindDownHour24.isFinite,
            sleepWindDownHour24 >= 0.0,
            sleepWindDownHour24 <= 24.0
        else {
            throw CalendarValidationError.invalidWindDownHour(sleepWindDownHour24)
        }
    }

    private static func validateDurations(
        gymMinutes: Int,
        walkMinutes: Int,
        bufferMinutes: Int
    ) throws {
        try validateRange(
            gymMinutes,
            field: "preferredGymDurationMinutes",
            min: minGymDurationMinutes,
            max: maxGymDurationMinutes
        )
        try validateRange(
            walkMinutes,
            field: "preferredWalkDurationMinutes",
            min: minWalkDurationMinutes,
            max: maxWalkDurationMinutes
        )
        try validateRange(
            bufferMinutes,
            field: "bufferMinutes",
            min: minBufferMinutes,
            max: maxBufferMinutes
        )
    }

    private static func validateRange(_ value: Int, field: String, min: Int, max: Int) throws {
        guard value >= min, value <= max else {
            throw CalendarValidationError.outOfBoundsDuration(
                field: field,
                value: value,
                min: min,
                max: max
            )
        }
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

/// Combined day planning result containing non-overlapping gym and walk recommendations plus free intervals.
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
