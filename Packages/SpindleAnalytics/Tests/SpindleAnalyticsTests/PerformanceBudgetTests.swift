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
    private func yearOfSnapshots(from baseDate: Date, calendar: Calendar) throws -> [DailyHealthSnapshot] {
        let set = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 100,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 5
        )
        var dice = SeededGenerator(seed: 1)
        let lateNights = (0 ..< 365).map { _ in dice.nextInt(in: 0 ... 2) == 0 }
        return lateNights.indices.map { idx in
            let day = baseDate.addingTimeInterval(Double(idx) * 86400)
            let lateNight = lateNights[idx]
            // No training on the day after a late night, which the scan has to find.
            let trained = idx == 0 || !lateNights[idx - 1]
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: calendar),
                day: day,
                steps: 7500 + (idx % 4000),
                activeEnergyKcal: 450,
                sleep: SleepRecord(
                    durationHours: lateNight ? 6.0 : 7.8,
                    bedtimeHour24: lateNight ? 24.0 : 22.3
                ),
                nutrition: DailyNutrition(
                    caloriesKcal: 2400,
                    proteinGrams: 165,
                    carbsGrams: 250,
                    fatGrams: 75,
                    targetCaloriesKcal: 2400,
                    targetProteinGrams: 170
                ),
                mood: MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2),
                workouts: trained ? [WorkoutSession(startedAt: day, durationMinutes: 45, sets: [set])] : []
            )
        }
    }

    @Test("PERF-1: 365-day pillar scoring and the pattern scan stay under 150ms")
    func annualWindowScoringAndPatternLatencyBudget() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let baseDate = Date(timeIntervalSince1970: 1_760_000_000)
        let yearSnapshots = try yearOfSnapshots(from: baseDate, calendar: calendar)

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
                caffeine: [],
                now: yearSnapshots[364].day,
                calendar: calendar
            )
            #expect(!PatternFinder().patterns(in: input).isEmpty)
        }

        #expect(scoresDuration < .milliseconds(150))
        #expect(patternDuration < .milliseconds(150))
    }
}
