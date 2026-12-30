/// Canonical identifier for the five Bio-Coach motivating health pillars.
public enum PillarKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case physique
    case longevity
    case strength
    case consistency
    case readiness

    public var id: String {
        rawValue
    }

    public var title: String {
        switch self {
        case .physique: "Physique"
        case .longevity: "Longevity"
        case .strength: "Strength"
        case .consistency: "Consistency"
        case .readiness: "Readiness"
        }
    }

    public var fullTitle: String {
        self == .readiness ? "Readiness & Mind" : title
    }
}

/// Configurable thresholds governing daily goal completion across all five pillars.
public struct PillarGoalThresholds: Codable, Equatable, Sendable {
    public let dailyStepGoal: Int
    public let sleepHoursGoal: Double
    public let proteinTargetRatio: Double
    public let hydrationTargetRatio: Double
    public let weeklyWorkoutTarget: Int
    public let minimumStrengthWorkingSets: Int

    public static let standard = Self(
        uncheckedDailyStepGoal: 8000,
        sleepHoursGoal: 7.0,
        proteinTargetRatio: 0.85,
        hydrationTargetRatio: 0.85,
        weeklyWorkoutTarget: 4,
        minimumStrengthWorkingSets: 1
    )

    private init(
        uncheckedDailyStepGoal: Int,
        sleepHoursGoal: Double,
        proteinTargetRatio: Double,
        hydrationTargetRatio: Double,
        weeklyWorkoutTarget: Int,
        minimumStrengthWorkingSets: Int
    ) {
        dailyStepGoal = uncheckedDailyStepGoal
        self.sleepHoursGoal = sleepHoursGoal
        self.proteinTargetRatio = proteinTargetRatio
        self.hydrationTargetRatio = hydrationTargetRatio
        self.weeklyWorkoutTarget = weeklyWorkoutTarget
        self.minimumStrengthWorkingSets = minimumStrengthWorkingSets
    }

    public init(
        dailyStepGoal: Int = 8000,
        sleepHoursGoal: Double = 7.0,
        proteinTargetRatio: Double = 0.85,
        hydrationTargetRatio: Double = 0.85,
        weeklyWorkoutTarget: Int = 4,
        minimumStrengthWorkingSets: Int = 1
    ) throws {
        try Self.validateRange("dailyStepGoal", dailyStepGoal, min: 1000, max: 50000)
        try Self.validateScaled("sleepHoursGoal", sleepHoursGoal, scale: 10, min: 40, max: 120)
        try Self.validateScaled("proteinTargetRatio", proteinTargetRatio, scale: 100, min: 50, max: 100)
        try Self.validateScaled("hydrationTargetRatio", hydrationTargetRatio, scale: 100, min: 50, max: 100)
        try Self.validateRange("weeklyWorkoutTarget", weeklyWorkoutTarget, min: 1, max: 7)
        try Self.validateRange("minimumStrengthWorkingSets", minimumStrengthWorkingSets, min: 1, max: 20)
        self.dailyStepGoal = dailyStepGoal
        self.sleepHoursGoal = sleepHoursGoal
        self.proteinTargetRatio = proteinTargetRatio
        self.hydrationTargetRatio = hydrationTargetRatio
        self.weeklyWorkoutTarget = weeklyWorkoutTarget
        self.minimumStrengthWorkingSets = minimumStrengthWorkingSets
    }

    private static func validateRange(_ field: String, _ value: Int, min: Int, max: Int) throws {
        guard (min ... max).contains(value) else {
            throw DomainValidationError.outOfRange(field: field, value: value, min: min, max: max)
        }
    }

    private static func validateScaled(
        _ field: String,
        _ value: Double,
        scale: Double,
        min: Int,
        max: Int
    ) throws {
        let scaled = Int((value * scale).rounded())
        guard value.isFinite, (min ... max).contains(scaled) else {
            throw DomainValidationError.outOfRange(field: field, value: scaled, min: min, max: max)
        }
    }
}
