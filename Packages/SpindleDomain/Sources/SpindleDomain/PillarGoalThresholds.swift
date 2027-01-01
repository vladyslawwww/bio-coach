/// The five things Spindle helps with. Everything that is tracked counts in exactly one of them.
public enum PillarKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case food
    case movement
    case strength
    case mind
    case sleep

    public var id: String {
        rawValue
    }

    public var title: String {
        switch self {
        case .food: "Food"
        case .movement: "Movement"
        case .strength: "Strength"
        case .mind: "Mind"
        case .sleep: "Sleep"
        }
    }
}

/// Configurable thresholds governing daily goal completion across all five pillars.
public struct PillarGoalThresholds: Codable, Equatable, Sendable {
    public let dailyStepGoal: Int
    public let sleepHoursGoal: Double
    public let proteinTargetRatio: Double
    public let hydrationTargetRatio: Double
    public let weeklyWorkoutTarget: Int
    public let weeklyCheckInTarget: Int

    /// What makes a workout count as a session. A rule of the app, so it is never saved with the goals.
    public static let minimumStrengthWorkingSets = 3
    /// Cardio that meets the day's movement without the steps.
    public static let dailyCardioMinutes = 30

    public static let standard = Self(
        uncheckedDailyStepGoal: 7000,
        sleepHoursGoal: 7.0,
        proteinTargetRatio: 0.85,
        hydrationTargetRatio: 0.85,
        weeklyWorkoutTarget: 4,
        weeklyCheckInTarget: 5
    )

    private enum CodingKeys: String, CodingKey {
        case dailyStepGoal, sleepHoursGoal, proteinTargetRatio, hydrationTargetRatio
        case weeklyWorkoutTarget, weeklyCheckInTarget
    }

    private init(
        uncheckedDailyStepGoal: Int,
        sleepHoursGoal: Double,
        proteinTargetRatio: Double,
        hydrationTargetRatio: Double,
        weeklyWorkoutTarget: Int,
        weeklyCheckInTarget: Int
    ) {
        dailyStepGoal = uncheckedDailyStepGoal
        self.sleepHoursGoal = sleepHoursGoal
        self.proteinTargetRatio = proteinTargetRatio
        self.hydrationTargetRatio = hydrationTargetRatio
        self.weeklyWorkoutTarget = weeklyWorkoutTarget
        self.weeklyCheckInTarget = weeklyCheckInTarget
    }

    public init(
        dailyStepGoal: Int = 7000,
        sleepHoursGoal: Double = 7.0,
        proteinTargetRatio: Double = 0.85,
        hydrationTargetRatio: Double = 0.85,
        weeklyWorkoutTarget: Int = 4,
        weeklyCheckInTarget: Int = 5
    ) throws {
        try Self.validateRange("dailyStepGoal", dailyStepGoal, min: 1000, max: 50000)
        try Self.validateDouble("sleepHoursGoal", sleepHoursGoal, min: 4.0, max: 12.0, scale: 10)
        try Self.validateDouble("proteinTargetRatio", proteinTargetRatio, min: 0.5, max: 1.0, scale: 100)
        try Self.validateDouble("hydrationTargetRatio", hydrationTargetRatio, min: 0.5, max: 1.0, scale: 100)
        try Self.validateRange("weeklyWorkoutTarget", weeklyWorkoutTarget, min: 1, max: 7)
        try Self.validateRange("weeklyCheckInTarget", weeklyCheckInTarget, min: 1, max: 7)
        self.dailyStepGoal = dailyStepGoal
        self.sleepHoursGoal = sleepHoursGoal
        self.proteinTargetRatio = proteinTargetRatio
        self.hydrationTargetRatio = hydrationTargetRatio
        self.weeklyWorkoutTarget = weeklyWorkoutTarget
        self.weeklyCheckInTarget = weeklyCheckInTarget
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            dailyStepGoal: container.decode(Int.self, forKey: .dailyStepGoal),
            sleepHoursGoal: container.decode(Double.self, forKey: .sleepHoursGoal),
            proteinTargetRatio: container.decode(Double.self, forKey: .proteinTargetRatio),
            hydrationTargetRatio: container.decode(Double.self, forKey: .hydrationTargetRatio),
            weeklyWorkoutTarget: container.decode(Int.self, forKey: .weeklyWorkoutTarget),
            weeklyCheckInTarget: container.decode(Int.self, forKey: .weeklyCheckInTarget)
        )
    }

    private static func validateRange(_ field: String, _ value: Int, min: Int, max: Int) throws {
        guard (min ... max).contains(value) else {
            throw DomainValidationError.outOfRange(field: field, value: value, min: min, max: max)
        }
    }

    private static func validateDouble(
        _ field: String,
        _ value: Double,
        min minVal: Double,
        max maxVal: Double,
        scale: Double
    ) throws {
        guard value.isFinite, value >= minVal, value <= maxVal else {
            let safeValue = value.isFinite
                ? Int(Swift.max(Double(Int.min / 2), Swift.min(Double(Int.max / 2), value * scale)))
                : Int.max
            throw DomainValidationError.outOfRange(
                field: field,
                value: safeValue,
                min: Int((minVal * scale).rounded()),
                max: Int((maxVal * scale).rounded())
            )
        }
    }
}
