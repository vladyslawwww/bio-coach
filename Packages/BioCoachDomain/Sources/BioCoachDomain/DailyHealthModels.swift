public import Foundation

/// Daily nutrition totals typically synchronized from Fitatu via Apple HealthKit.
public struct DailyNutrition: Codable, Equatable, Sendable {
    public let caloriesKcal: Int
    public let proteinGrams: Double
    public let carbsGrams: Double
    public let fatGrams: Double
    public let targetCaloriesKcal: Int
    public let targetProteinGrams: Double
    public let source: DataSourceKind

    public init(
        caloriesKcal: Int,
        proteinGrams: Double,
        carbsGrams: Double,
        fatGrams: Double,
        targetCaloriesKcal: Int,
        targetProteinGrams: Double,
        source: DataSourceKind = .fitatuViaHealthKit
    ) {
        self.caloriesKcal = max(0, caloriesKcal)
        self.proteinGrams = max(0, proteinGrams)
        self.carbsGrams = max(0, carbsGrams)
        self.fatGrams = max(0, fatGrams)
        self.targetCaloriesKcal = max(1, targetCaloriesKcal)
        self.targetProteinGrams = max(1, targetProteinGrams)
        self.source = source
    }
}

/// Nightly sleep record with local bedtime hour (24h scale, e.g., 23.5 = 23:30, 24.5 = 00:30).
public struct SleepRecord: Codable, Equatable, Sendable {
    public let durationHours: Double
    /// Bedtime expressed in continuous evening hours (e.g., 22.5 = 22:30, 24.5 = 00:30 next day).
    public let bedtimeHour24: Double
    public let restingHeartRateBpm: Double?
    public let hrvMilliseconds: Double?

    public init(
        durationHours: Double,
        bedtimeHour24: Double,
        restingHeartRateBpm: Double? = nil,
        hrvMilliseconds: Double? = nil
    ) {
        self.durationHours = max(0, durationHours)
        self.bedtimeHour24 = bedtimeHour24
        self.restingHeartRateBpm = restingHeartRateBpm
        self.hrvMilliseconds = hrvMilliseconds
    }
}

/// Daily resting heart rate and heart rate variability metrics from Apple HealthKit or connected monitors.
public struct HeartMetrics: Codable, Equatable, Sendable {
    public let restingHeartRateBpm: Double?
    public let hrvMilliseconds: Double?

    public init(
        restingHeartRateBpm: Double? = nil,
        hrvMilliseconds: Double? = nil
    ) {
        self.restingHeartRateBpm = restingHeartRateBpm.map { max(0, $0) }
        self.hrvMilliseconds = hrvMilliseconds.map { max(0, $0) }
    }

    public var restingHeartRateBPM: Double? {
        restingHeartRateBpm
    }

    public var hrvSDNNMs: Double? {
        hrvMilliseconds
    }
}

/// Daily subjective mood and ADHD friction check-in (1...5 scale).
public struct MoodCheckIn: Codable, Equatable, Sendable {
    public let moodScore: Int
    public let energyScore: Int
    public let stressScore: Int

    public init(moodScore: Int, energyScore: Int, stressScore: Int) {
        self.moodScore = min(max(moodScore, 1), 5)
        self.energyScore = min(max(energyScore, 1), 5)
        self.stressScore = min(max(stressScore, 1), 5)
    }
}

/// Unified daily health snapshot combining trackers, Fitatu/HealthKit nutrition, workouts, and mood.
public struct DailyHealthSnapshot: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let day: Date
    public let steps: Int
    public let activeEnergyKcal: Int
    public let sleep: SleepRecord?
    public let nutrition: DailyNutrition?
    public let mood: MoodCheckIn?
    public let workouts: [WorkoutSession]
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
        heart: HeartMetrics? = nil
    ) {
        self.id = id
        self.day = day
        self.steps = max(0, steps)
        self.activeEnergyKcal = max(0, activeEnergyKcal)
        self.sleep = sleep
        self.nutrition = nutrition
        self.mood = mood
        self.workouts = workouts
        self.heart = heart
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
