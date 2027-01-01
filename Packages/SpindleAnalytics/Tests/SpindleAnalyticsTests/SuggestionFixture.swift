import Foundation
import SpindleAnalytics
import SpindleDomain

enum SuggestionFixture {
    /// Wednesday, 1 April 2026, noon.
    static let now = Date(timeIntervalSince1970: 1_775_044_800)
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }

    static func found(
        _ logs: Logs,
        config: DailyRoutineConfig = .standard,
        overrides: [RoutineDayOverride] = [],
        result: BodyGoal? = nil,
        food: NutritionDailyTarget? = nil
    ) throws -> [Suggestion] {
        try SuggestionEngine.suggestions(
            archive: DailyRoutineArchive(
                config: config,
                dayOverrides: Dictionary(uniqueKeysWithValues: overrides.map { ($0.dayID, $0) })
            ),
            goals: GoalSettings(result: result, pillars: config.pillarThresholds, food: food),
            input: logs.input()
        )
    }

    static func goal(_ measure: BodyGoal.Measure) throws -> BodyGoal {
        try BodyGoal(measure: measure, start: 80, startedOn: now, target: 80, pacePerWeek: 0)
    }
}

/// What someone logged, by days ago.
struct Logs {
    var water: [Int] = []
    var coffee: [Int] = []
    var coffeeHour = 8.0
    var moods: [Int] = []
    var weights: [Int] = []
    var weightSource = DataSourceKind.manualEntry
    var schedule: MeasurementCheckInSchedule?
    var workouts: [Int] = []
    var workoutHour = 13.0
    var steps: [Int] = []
    var stepCount = 0
    var pauses: [RoutinePause] = []

    static func at(_ daysAgo: Int, _ hour: Double) -> Date {
        SuggestionFixture.now.addingTimeInterval(-Double(daysAgo) * 86400 + (hour - 12) * 3600)
    }

    private func weighIns() throws -> [MeasurementCheckIn] {
        try weights.map { day in
            let id = UUID()
            return try MeasurementCheckIn(id: id, scheduledAt: Self.at(day, 7), readings: [
                BodyMeasurementReading(
                    checkInID: id,
                    kind: .weight,
                    value: 80,
                    recordedAt: Self.at(day, 7),
                    source: weightSource
                ),
            ])
        }
    }

    func input() throws -> HistoricalAnalytics3DEngine.Input {
        let set = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 80,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 3,
            perceivedTension: 3
        )
        let healthDays = Set(moods).union(steps).sorted().map { day in
            DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(
                    for: Self.at(day, 12),
                    calendar: SuggestionFixture.calendar
                ),
                day: Self.at(day, 12),
                steps: steps.contains(day) ? stepCount : 0,
                activeEnergyKcal: 0,
                mood: moods.contains(day)
                    ? MoodCheckIn(moodScore: 3, energyScore: 3, stressScore: 3) : nil
            )
        }
        return try .fixture(
            workouts: workouts.map {
                WorkoutSession(
                    startedAt: Self.at($0, workoutHour), durationMinutes: 40, sets: [set, set, set]
                )
            },
            days: healthDays,
            wellness: WellnessRoutineSnapshot(
                waterLogs: water.map {
                    try WaterIntakeLog(amountMillilitres: 500, loggedAt: Self.at($0, 10))
                },
                caffeineLogs: coffee.map {
                    try CaffeineIntakeLog(
                        milligrams: 80, source: .espresso, loggedAt: Self.at($0, coffeeHour)
                    )
                },
                routinePauses: pauses
            ),
            measurements: MeasurementCheckInSnapshot(schedule: schedule, checkIns: weighIns()),
            now: SuggestionFixture.now,
            calendar: SuggestionFixture.calendar
        )
    }
}
