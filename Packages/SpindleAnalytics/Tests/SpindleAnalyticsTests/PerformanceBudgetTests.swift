import Foundation
import SpindleAnalytics
import SpindleDomain
import SpindleTestSupport
import Testing

/// Runs only in `scripts/perf-gate.sh`, because the rest of the suite shares the processor and would be timed
/// too.
@Suite(
    "SpindleAnalytics Performance Budgets",
    .enabled(if: ProcessInfo.processInfo.environment["SPINDLE_PERF_GATE"] == "1")
)
struct PerformanceBudgetTests {
    /// A year in which every series varies from day to day. Constant ones are skipped by the scan, so they
    /// would make it look faster than it is for a person.
    private func year(from baseDate: Date, calendar: Calendar) throws -> [DailyHealthSnapshot] {
        var dice = SeededGenerator(seed: 1)
        var wasLate = false
        return try (0 ..< 365).map { index in
            let day = baseDate.addingTimeInterval(Double(index) * 86400)
            let isLate = dice.nextInt(in: 0 ... 2) == 0
            // No training after a late night, which the scan has to find.
            let workouts = wasLate ? [] : try [workout(on: day, &dice)]
            let mood = MoodCheckIn(
                moodScore: dice.nextInt(in: 1 ... 5),
                energyScore: wasLate ? dice.nextInt(in: 1 ... 3) : dice.nextInt(in: 2 ... 5),
                stressScore: dice.nextInt(in: 1 ... 5)
            )
            wasLate = isLate
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: calendar),
                day: day,
                steps: dice.nextInt(in: 2000 ... 16000),
                activeEnergyKcal: dice.nextInt(in: 200 ... 900),
                sleep: SleepRecord(
                    durationHours: dice.nextDouble(in: 5 ... 9),
                    bedtimeHour24: dice.nextDouble(in: isLate ? 24 ... 26 : 21.5 ... 23.5),
                    restingHeartRateBpm: dice.nextDouble(in: 48 ... 62),
                    hrvMilliseconds: dice.nextDouble(in: 30 ... 90)
                ),
                nutrition: DailyNutrition(
                    caloriesKcal: dice.nextInt(in: 1700 ... 3100),
                    proteinGrams: dice.nextDouble(in: 80 ... 210),
                    carbsGrams: dice.nextDouble(in: 120 ... 400),
                    fatGrams: dice.nextDouble(in: 40 ... 120),
                    targetCaloriesKcal: 2400,
                    targetProteinGrams: 170
                ),
                mood: mood,
                workouts: workouts
            )
        }
    }

    /// Five exercises of four sets, from a pool of twelve.
    private func workout(on day: Date, _ dice: inout SeededGenerator) throws -> WorkoutSession {
        let names = ExerciseCatalog.all.prefix(12).map(\.name)
        let first = dice.nextInt(in: 0 ... 11)
        let sets = try (0 ..< 20).map { index in
            try ExerciseSetLog(
                exerciseName: names[(first + index / 4) % names.count],
                loadKg: Double(dice.nextInt(in: 20 ... 140)),
                reps: dice.nextInt(in: 4 ... 15),
                rir: dice.nextInt(in: 0 ... 4),
                mindMuscleConnection: 4,
                perceivedTension: 4
            )
        }
        return WorkoutSession(startedAt: day, durationMinutes: 60, sets: sets)
    }

    @Test("PERF-1: 365-day pillar scoring and the pattern scan stay under 150ms")
    func annualWindowScoringAndPatternLatencyBudget() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let baseDate = Date(timeIntervalSince1970: 1_760_000_000)
        let yearSnapshots = try year(from: baseDate, calendar: calendar)
        var dice = SeededGenerator(seed: 2)
        let caffeine = try yearSnapshots.map {
            try CaffeineIntakeLog(
                milligrams: dice.nextInt(in: 40 ... 320), source: .espresso, loggedAt: $0.day
            )
        }

        // Each is timed on its first call, as the app makes it.
        let clock = ContinuousClock()
        let scoresDuration = clock.measure {
            let input = HistoricalAnalytics3DEngine.Input.fixture(
                workouts: yearSnapshots.flatMap(\.workouts),
                days: yearSnapshots,
                now: yearSnapshots[364].day,
                calendar: calendar
            )
            let days = PillarCalendarEngine.range(from: baseDate, to: input.referenceDate, input: input)
            #expect(PillarCalendarEngine.averages(of: days).count == 5)
        }
        let patternDuration = clock.measure {
            let input = PatternFinder.Input(
                snapshots: yearSnapshots,
                sessions: yearSnapshots.flatMap(\.workouts),
                cardio: [],
                caffeine: caffeine,
                now: yearSnapshots[364].day,
                calendar: calendar
            )
            #expect(!PatternFinder().patterns(in: input).isEmpty)
        }

        print("PERF-1 scores \(scoresDuration), patterns \(patternDuration)")
        #expect(scoresDuration < .milliseconds(150))
        #expect(patternDuration < .milliseconds(150))
    }
}
