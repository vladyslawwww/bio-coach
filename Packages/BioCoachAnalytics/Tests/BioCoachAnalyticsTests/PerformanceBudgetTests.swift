import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("BioCoachAnalytics Performance Budgets")
struct PerformanceBudgetTests {
    @Test("PERF-1: 365-day pillar scoring and causality scan stay under 150ms")
    func annualWindowScoringAndCausalityLatencyBudget() throws {
        let baseDate = Date(timeIntervalSince1970: 1_760_000_000)
        let set = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 100,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 5
        )

        let yearSnapshots = (0 ..< 365).map { idx in
            let day = baseDate.addingTimeInterval(Double(idx) * 86400)
            let lateNight = idx % 3 == 0
            let trained = idx % 3 != 1
            return DailyHealthSnapshot(
                id: "day-\(idx)",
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

        let clock = ContinuousClock()
        let scoresDuration = clock.measure {
            let scores = PillarScoringEngine().score(window: yearSnapshots)
            #expect((0 ... 100).contains(scores.overall))
        }
        let causalityDuration = clock.measure {
            let finding = CausalityCorrelationEngine().analyzeLateBedtimeGymSkip(snapshots: yearSnapshots)
            #expect(finding != nil)
        }

        #expect(scoresDuration < .milliseconds(150))
        #expect(causalityDuration < .milliseconds(150))
    }
}
