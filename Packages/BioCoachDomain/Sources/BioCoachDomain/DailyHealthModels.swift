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

    public func replacingNutrition(_ record: DailyNutrition?) -> Self {
        Self(
            id: id,
            day: day,
            steps: steps,
            activeEnergyKcal: activeEnergyKcal,
            sleep: sleep,
            nutrition: record,
            mood: mood,
            workouts: workouts,
            importedActivities: importedActivities,
            heart: heart,
            hasMeasuredSteps: hasMeasuredSteps,
            hasMeasuredActiveEnergy: hasMeasuredActiveEnergy
        )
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
