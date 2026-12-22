public import Foundation

/// Unified daily health snapshot combining trackers, Fitatu/HealthKit nutrition, workouts, and mood.
public struct DailyHealthSnapshot: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let day: Date
    public let steps: Int
    public let activeEnergyKcal: Int
    public let hasMeasuredSteps: Bool
    public let hasMeasuredActiveEnergy: Bool
    public let sleep: SleepRecord?
    public let nutrition: DailyNutrition?
    public let mood: MoodCheckIn?
    public let workouts: [WorkoutSession]
    public let importedActivities: [ImportedActivity]
    public let heart: HeartMetrics?

    public init(
        id: String,
        day: Date,
        steps: Int,
        activeEnergyKcal: Int,
        sleep: SleepRecord? = nil,
        nutrition: DailyNutrition? = nil,
        mood: MoodCheckIn? = nil,
        workouts: [WorkoutSession] = [],
        importedActivities: [ImportedActivity] = [],
        heart: HeartMetrics? = nil,
        hasMeasuredSteps: Bool? = nil,
        hasMeasuredActiveEnergy: Bool? = nil
    ) {
        let clampedSteps = max(0, steps)
        let clampedEnergy = max(0, activeEnergyKcal)
        self.id = id
        self.day = day
        self.steps = clampedSteps
        self.activeEnergyKcal = clampedEnergy
        self.hasMeasuredSteps = hasMeasuredSteps ?? (clampedSteps > 0)
        self.hasMeasuredActiveEnergy = hasMeasuredActiveEnergy ?? (clampedEnergy > 0)
        self.sleep = sleep
        self.nutrition = nutrition
        self.mood = mood
        self.workouts = workouts
        self.importedActivities = importedActivities
        self.heart = heart
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedSteps = try max(0, container.decode(Int.self, forKey: .steps))
        let decodedEnergy = try max(0, container.decode(Int.self, forKey: .activeEnergyKcal))
        id = try container.decode(String.self, forKey: .id)
        day = try container.decode(Date.self, forKey: .day)
        steps = decodedSteps
        activeEnergyKcal = decodedEnergy
        hasMeasuredSteps = try container.decodeIfPresent(Bool.self, forKey: .hasMeasuredSteps)
            ?? (decodedSteps > 0)
        hasMeasuredActiveEnergy = try container.decodeIfPresent(Bool.self, forKey: .hasMeasuredActiveEnergy)
            ?? (decodedEnergy > 0)
        sleep = try container.decodeIfPresent(SleepRecord.self, forKey: .sleep)
        nutrition = try container.decodeIfPresent(DailyNutrition.self, forKey: .nutrition)
        mood = try container.decodeIfPresent(MoodCheckIn.self, forKey: .mood)
        workouts = try container.decodeIfPresent([WorkoutSession].self, forKey: .workouts) ?? []
        importedActivities = try container.decodeIfPresent(
            [ImportedActivity].self,
            forKey: .importedActivities
        ) ?? []
        heart = try container.decodeIfPresent(HeartMetrics.self, forKey: .heart)
    }

    public var measuredSteps: Int? {
        hasMeasuredSteps ? steps : nil
    }

    public var measuredActiveEnergyKcal: Int? {
        hasMeasuredActiveEnergy ? activeEnergyKcal : nil
    }

    public var didTrain: Bool {
        !workouts.isEmpty
    }

    public var restingHeartRateBpm: Double? {
        heart?.restingHeartRateBpm ?? sleep?.restingHeartRateBpm
    }

    public var hrvMilliseconds: Double? {
        heart?.hrvMilliseconds ?? sleep?.hrvMilliseconds
    }

    /// Formats a local calendar day key (`YYYY-MM-DD`) in the given calendar's timezone.
    public static func dayIdentifier(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 0
        let month = components.month ?? 0
        let day = components.day ?? 0
        return String(format: "%04d-%02d-%02d", year, month, day)
    }
}

/// Gym membership financial return on investment.
public struct GymMembershipROI: Codable, Equatable, Sendable {
    public let monthlyFee: Double
    public let currencyCode: String
    public let visitsInPeriod: Int

    public init(monthlyFee: Double, currencyCode: String, visitsInPeriod: Int) {
        self.monthlyFee = max(0, monthlyFee)
        self.currencyCode = currencyCode
        self.visitsInPeriod = max(0, visitsInPeriod)
    }

    public var costPerVisit: Double? {
        guard visitsInPeriod > 0 else {
            return nil
        }
        return monthlyFee / Double(visitsInPeriod)
    }
}

/// Five motivating Bio-Coach pillar scores (0...100).
public struct CoachPillarScores: Codable, Equatable, Sendable {
    public let physique: Int
    public let longevity: Int
    public let strength: Int
    public let consistency: Int
    public let readiness: Int

    public init(physique: Int, longevity: Int, strength: Int, consistency: Int, readiness: Int) {
        self.physique = Self.clamp(physique)
        self.longevity = Self.clamp(longevity)
        self.strength = Self.clamp(strength)
        self.consistency = Self.clamp(consistency)
        self.readiness = Self.clamp(readiness)
    }

    public var overall: Int {
        Int(
            (Double(physique) * 0.22
                + Double(longevity) * 0.22
                + Double(strength) * 0.22
                + Double(consistency) * 0.20
                + Double(readiness) * 0.14).rounded()
        )
    }

    private static func clamp(_ value: Int) -> Int {
        min(max(value, 0), 100)
    }
}

/// Deterministic correlation or lagged behavioral finding surfaced to the user and AI coach.
public struct CorrelationFinding: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let triggerSummary: String
    public let outcomeSummary: String
    /// Relative probability or metric delta (e.g. +0.42 = +42 percentage points higher skip rate).
    public let effectDelta: Double
    public let sampleSize: Int
    public let actionableNudge: String

    public init(
        id: String,
        triggerSummary: String,
        outcomeSummary: String,
        effectDelta: Double,
        sampleSize: Int,
        actionableNudge: String
    ) {
        self.id = id
        self.triggerSummary = triggerSummary
        self.outcomeSummary = outcomeSummary
        self.effectDelta = effectDelta
        self.sampleSize = sampleSize
        self.actionableNudge = actionableNudge
    }
}
