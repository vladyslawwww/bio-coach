import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

extension PersonalRecapRegressionTests {
    @Test("AC-4: a pattern comes from workouts logged in Spindle, and a hidden one stays away")
    func patternFromLoggedWorkouts() throws {
        let (training, snapshots) = try Self.longerSleepAfterTraining()
        let workouts = try training.map {
            try WorkoutSession(
                startedAt: $0, durationMinutes: 40, sets: [Self.set("Bench Press", kg: 80)]
            )
        }
        let now = try Self.date(month: 6, day: 30)
        let input = HistoricalAnalytics3DEngine.Input.fixture(
            workouts: workouts, days: snapshots, now: now, calendar: Self.calendar
        )
        let quarter = try #require(PersonalRecap.build(kind: .quarter, containing: now, input: input))
        let pattern = try #require(quarter.pages.first { $0.isPattern })
        #expect(pattern.id == "pattern-training-sleep")
        #expect(pattern.detail.contains("A pattern, not proof."))
        // One week is too short to call anything a pattern.
        let week = PersonalRecap.build(kind: .week, containing: now, input: input)
        #expect(week?.pages.contains { $0.isPattern } != true)
        let hidden = PersonalRecap.build(
            kind: .quarter, containing: now, input: input, hiddenPatterns: ["training-sleep"]
        )
        #expect(hidden?.pages.contains { $0.id == "pattern-training-sleep" } == false)
    }

    @Test("A run logged in Spindle makes a training day, like one from Apple Health")
    func patternFromLoggedRuns() throws {
        let (training, snapshots) = try Self.longerSleepAfterTraining()
        // Every other workout is a run.
        let lifts = try training.enumerated().filter { $0.offset.isMultiple(of: 2) }.map {
            try WorkoutSession(
                startedAt: $0.element, durationMinutes: 40, sets: [Self.set("Bench Press", kg: 80)]
            )
        }
        let runs = try training.enumerated().filter { !$0.offset.isMultiple(of: 2) }.map {
            try ConditioningSession(activity: "Run", startedAt: $0.element, durationSeconds: 1800)
        }
        let now = try Self.date(month: 6, day: 30)
        func detail(_ cardio: [ConditioningSession]) -> String? {
            PersonalRecap.build(
                kind: .quarter,
                containing: now,
                input: .fixture(
                    workouts: lifts, days: snapshots, cardio: cardio, now: now, calendar: Self.calendar
                )
            )?.pages.first { $0.id == "pattern-training-sleep" }?.detail
        }
        let counted = try #require(detail(runs)).replacing(",", with: ".")
        #expect(counted.contains("8.1") && counted.contains("6.6"), "\(counted)")
        #expect(detail([])?.replacing(",", with: ".") != counted)
    }

    /// Trained on uneven days, and slept longer the night after. Snapshots hold no workout.
    private static func longerSleepAfterTraining() throws
        -> (training: [Date], snapshots: [DailyHealthSnapshot])
    {
        var random = UInt64(7)
        let trained = (0 ..< 90).map { _ in
            random = random &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return random >> 62 < 2
        }
        let start = try Self.date(month: 4, day: 1)
        let days = try (0 ..< 90)
            .map { try #require(Self.calendar.date(byAdding: .day, value: $0, to: start)) }
        let snapshots = days.indices.map { index in
            DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: days[index], calendar: Self.calendar),
                day: days[index],
                steps: 6000,
                activeEnergyKcal: 300,
                sleep: SleepRecord(
                    durationHours: (index > 0 && trained[index - 1] ? 8 : 6.5) + Double(index % 3) * 0.1,
                    bedtimeHour24: 23,
                    attributedToWakeDay: true
                )
            )
        }
        return (days.indices.filter { trained[$0] }.map { days[$0] }, snapshots)
    }
}
