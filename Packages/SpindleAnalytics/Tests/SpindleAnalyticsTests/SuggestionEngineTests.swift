import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Suggestions")
struct SuggestionEngineTests {
    /// Wednesday, 1 April 2026, noon.
    private static let now = Date(timeIntervalSince1970: 1_775_044_800)
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }

    /// What someone logged, by days ago.
    private struct Logs {
        var water: [Int] = []
        var coffee: [Int] = []
        var coffeeHour = 8.0
        var moods: [Int] = []
        var weights: [Int] = []
        var workouts: [Int] = []
        var workoutHour = 13.0
        var steps: [Int] = []
        var stepCount = 0
        var pauses: [RoutinePause] = []

        static func at(_ daysAgo: Int, _ hour: Double) -> Date {
            now.addingTimeInterval(-Double(daysAgo) * 86400 + (hour - 12) * 3600)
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
                        source: .manualEntry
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
                    id: DailyHealthSnapshot.dayIdentifier(for: Self.at(day, 12), calendar: calendar),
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
                measurements: MeasurementCheckInSnapshot(checkIns: weighIns()),
                now: now,
                calendar: calendar
            )
        }
    }

    private static func found(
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

    private static func goal(_ measure: BodyGoal.Measure) throws -> BodyGoal {
        try BodyGoal(measure: measure, start: 80, startedOn: now, target: 80, pacePerWeek: 0)
    }

    private func changes(_ suggestions: [Suggestion]) -> [SuggestedSetting] {
        suggestions.map(\.to)
    }

    @Test("Nothing to go on, nothing to say")
    func empty() throws {
        #expect(try Self.found(Logs()).isEmpty)
    }

    // MARK: - What a goal needs

    @Test("A goal offers the step it is measured by, and only when it is off the list")
    func needed() throws {
        let off = try DailyRoutineConfig.standard.updatingItem(id: "weighIn", isEnabled: false)
        #expect(try changes(Self.found(Logs(), config: off, result: Self.goal(.weight)))
            == [.isOnList(.weighIn, true)])
        #expect(try Self.found(Logs(), result: Self.goal(.weight)).isEmpty)
        #expect(try changes(Self.found(Logs(), result: Self.goal(.waist)))
            == [.isOnList(.bodyMeasurements, true)])
        #expect(try Self.found(Logs(), config: off).isEmpty)
    }

    @Test("A goal comes before a habit, and the food goal before both")
    func order() throws {
        let off = try DailyRoutineConfig.standard.updatingItem(id: "weighIn", isEnabled: false)
        let logs = Logs(water: Array(1 ... 20), coffee: Array(1 ... 20), weights: [30])
        // Aiming to lose faster than the limit, so the food goal has to move without any food logs.
        let fast = try BodyGoal(
            measure: .weight, start: 90, startedOn: Self.now, target: 80, pacePerWeek: 1
        )
        let found = try Self.found(
            logs, config: off, result: fast, food: NutritionDailyTarget(caloriesKcal: 1300, proteinGrams: 100)
        )
        #expect(found.map(\.id) == [
            "food", "weighIn.isOnList", "eveningCloseout.isOnList", "caffeineLog.isOnList",
        ])
        #expect(found.first?.reason
            == "Your food goal no longer fits your weight. The goal is \(1300.formatted()).")
    }

    // MARK: - Steps that are hardly done

    @Test("A step that is hardly done can leave the list after 14 days of use", arguments: [
        (13, 0, false), (14, 0, true), (20, 4, true), (20, 5, false),
    ])
    func unused(used: Int, done: Int, isOffered: Bool) throws {
        let ticks = (0 ..< done).map {
            RoutineDayOverride(
                dayID: DailyHealthSnapshot.dayIdentifier(
                    for: Logs.at($0 + 1, 12), calendar: Self.calendar
                ),
                completedItemIDs: ["eveningCloseout"]
            )
        }
        let logs = Logs(water: Array(1 ..< used + 1), weights: Array(1 ..< used + 1))
        let found = try Self.found(logs, overrides: ticks)
        #expect(changes(found) == (isOffered ? [.isOnList(.eveningCloseout, false)] : []))
        if done == 4 {
            #expect(found.first?.reason == "You did it on 4 of 20 days.")
        }
    }

    @Test("With a weight goal the weigh-in gets rarer and stays")
    func rarerWeighIn() throws {
        let logs = Logs(water: Array(1 ... 20), weights: [3, 9])
        let config = try DailyRoutineConfig.standard.updatingItem(id: "eveningCloseout", isEnabled: false)
        let found = try Self.found(logs, config: config, result: Self.goal(.weight))
        #expect(changes(found) == [.everyDays(.weighIn, 3)])
        #expect(try changes(Self.found(logs, config: config)) == [.isOnList(.weighIn, false)])
        let rare = try config.updatingItem(id: "weighIn", cadenceDays: 3)
        #expect(try Self.found(logs, config: rare, result: Self.goal(.weight)).isEmpty)
    }

    @Test("Paused days and today do not count as use")
    func pausedDays() throws {
        let logs = try Logs(
            water: Array(0 ... 14),
            weights: Array(0 ... 14),
            pauses: [RoutinePause(firstDay: Logs.at(5, 12), lastDay: Logs.at(5, 12))]
        )
        #expect(try Self.found(logs).isEmpty)
    }

    // MARK: - Another time, or not on the list yet

    @Test("A step moves to where it is really done", arguments: [
        (7, 0, false), (8, 0, true), (9, 3, true), (8, 3, false),
    ])
    func moved(evenings: Int, middays: Int, isOffered: Bool) throws {
        var input = Logs(workouts: Array(1 ..< evenings + 1), workoutHour: 19)
        let evening = try input.input()
        input.workouts = Array(evenings + 1 ..< evenings + middays + 1)
        input.workoutHour = 13
        let midday = try input.input()
        let found = SuggestionEngine.suggestions(
            archive: .empty,
            goals: GoalSettings(result: nil, pillars: .standard, food: nil),
            input: .fixture(
                workouts: evening.workouts + midday.workouts, now: Self.now, calendar: Self.calendar
            )
        )
        #expect(found.contains { $0.to == .slot(.workoutOrMVS, .evening) } == isOffered)
        if middays == 3, isOffered {
            let move = found.first { $0.id == "workoutOrMVS.slot" }
            #expect(move?.title == "Move training to the evening")
            #expect(move?.reason == "That is when you did it on 9 of 12 days.")
        }
    }

    @Test("Coffee is offered once it is logged on most days", arguments: [
        (11, 20, false), (12, 20, true), (8, 13, false), (9, 14, true),
    ])
    func missing(coffee: Int, used: Int, isOffered: Bool) throws {
        let logs = Logs(
            water: Array(1 ..< used + 1), coffee: Array(1 ..< coffee + 1), weights: Array(1 ..< used + 1)
        )
        let found = try Self.found(logs)
        let offer = found.first { $0.id == "caffeineLog.isOnList" }
        #expect((offer != nil) == isOffered)
        if coffee == 12 {
            #expect(offer?.title == "Put coffee on your list")
            #expect(offer?.reason == "You did it on 12 of 20 days.")
        }
    }

    // MARK: - Goals next to real weeks

    /// Monday 2 to Sunday 29 March are the last four whole weeks: 3 to 30 days ago.
    private func weekly(_ counts: [Int]) -> [Int] {
        counts.enumerated().flatMap { week, count in (0 ..< count).map { 3 + week * 7 + $0 } }
    }

    @Test("A weekly goal moves to what really happens, and a pause leaves it alone", arguments: [
        ([3, 2, 3, 2], 4, Int?.some(3)), ([3, 0, 2, 0], 4, nil), ([3, 2, 0, 2], 4, 3), ([4, 2, 1, 1], 4, nil),
        ([1, 1, 1, 1], 4, 2), ([1, 1, 1, 1], 2, nil), ([4, 5, 4, 6], 3, 4), ([7, 7, 7, 7], 3, 5),
        ([7, 7, 7, 7], 5, nil),
    ])
    func workouts(weeks: [Int], goal: Int, expected: Int?) throws {
        let config = try DailyRoutineConfig(
            pillarThresholds: PillarGoalThresholds(weeklyWorkoutTarget: goal)
        )
        var logs = Logs(workouts: weekly(weeks))
        let found = try Self.found(logs, config: config).first { $0.id == "workouts" }
        #expect(found?.to == expected.map { .workouts($0) })
        logs.pauses = try [RoutinePause(firstDay: Logs.at(12, 12), lastDay: Logs.at(12, 12))]
        #expect(try Self.found(logs, config: config).contains { $0.id == "workouts" } == false)
    }

    @Test("Check-ins can go down to one a week")
    func checkIns() throws {
        let found = try Self.found(Logs(moods: weekly([1, 1, 1, 1]))).first { $0.id == "checkIns" }
        #expect(found?.to == .checkIns(1))
        #expect(found?.title == "Aim for 1 check-in a week")
        #expect(found?.reason == "Your best of the last 4 weeks was 1. Your goal is 5.")
    }

    @Test("A step goal far from the average moves closer", arguments: [
        (4800, 14, Int?.some(6000)), (4900, 14, nil), (4800, 13, nil), (8300, 14, nil), (8400, 14, 8000),
        (16000, 14, 10000), (300, 14, 1000),
    ])
    func steps(average: Int, days: Int, expected: Int?) throws {
        let found = try Self.found(Logs(steps: Array(1 ..< days + 1), stepCount: average))
        #expect(changes(found) == (expected.map { [.steps($0)] } ?? []))
    }

    @Test("A goal already past 10,000 steps is not raised")
    func highStepGoal() throws {
        let config = try DailyRoutineConfig(pillarThresholds: PillarGoalThresholds(dailyStepGoal: 12000))
        #expect(try Self.found(Logs(steps: Array(1 ... 20), stepCount: 15000), config: config).isEmpty)
    }
}
