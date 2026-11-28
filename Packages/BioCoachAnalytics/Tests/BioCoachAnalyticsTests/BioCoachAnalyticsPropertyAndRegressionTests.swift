import BioCoachAnalytics
import BioCoachDomain
import BioCoachTestSupport
import Foundation
import Testing

private struct BedtimeDayFixture: Sendable {
    let offset: Int
    let bedtime: Double
    let trained: Bool
}

private func randomSnapshot(idx: Int, baseDate: Date, rng: inout SeededGenerator) -> DailyHealthSnapshot {
    DailyHealthSnapshot(
        id: "2026-11-\(idx + 1)",
        day: baseDate.addingTimeInterval(Double(idx) * 86400),
        steps: rng.nextInt(in: 0 ... 25000),
        activeEnergyKcal: rng.nextInt(in: 0 ... 2000),
        sleep: rng.nextBool()
            ? SleepRecord(
                durationHours: rng.nextDouble(in: 0 ... 12),
                bedtimeHour24: rng.nextDouble(in: 20 ... 28)
            )
            : nil,
        nutrition: rng.nextBool()
            ? DailyNutrition(
                caloriesKcal: rng.nextInt(in: 0 ... 5000),
                proteinGrams: rng.nextDouble(in: 0 ... 300),
                carbsGrams: rng.nextDouble(in: 0 ... 500),
                fatGrams: rng.nextDouble(in: 0 ... 200),
                targetCaloriesKcal: rng.nextInt(in: 1200 ... 4000),
                targetProteinGrams: rng.nextDouble(in: 80 ... 250)
            )
            : nil,
        mood: rng.nextBool()
            ? MoodCheckIn(
                moodScore: rng.nextInt(in: 1 ... 5),
                energyScore: rng.nextInt(in: 1 ... 5),
                stressScore: rng.nextInt(in: 1 ... 5)
            )
            : nil,
        workouts: []
    )
}

@Suite("BioCoachAnalytics Property & Regression Evals")
struct AnalyticsPropertyAndRegressionTests {
    @Test("AC-ANALYTICS-1: PillarScoringEngine produces valid 0...100 scores across arbitrary windows")
    func pillarScoringBoundsProperty() throws {
        let baseDate = Date(timeIntervalSince1970: 1_760_000_000)
        let engine = PillarScoringEngine(dailyStepGoal: 8000, targetWorkoutsPerWeek: 4)

        try checkProperty(
            "PillarScoringEngine output bounds",
            trials: 100,
            seed: 2026,
            generate: { rng in
                let count = rng.nextInt(in: 0 ... 14)
                return (0 ..< count).map { idx in
                    randomSnapshot(idx: idx, baseDate: baseDate, rng: &rng)
                }
            },
            predicate: { snapshots in
                let scores = engine.score(window: snapshots)
                let range = 0 ... 100
                return range.contains(scores.physique)
                    && range.contains(scores.longevity)
                    && range.contains(scores.strength)
                    && range.contains(scores.consistency)
                    && range.contains(scores.readiness)
                    && range.contains(scores.overall)
            }
        )
    }

    @Test("AC-ANALYTICS-2: Regression - unordered input snapshots still detect late-bedtime gym skips")
    func unorderedSnapshotsStillDetectCorrelation() throws {
        let baseDate = Date(timeIntervalSince1970: 1_760_000_000)
        let set = try ExerciseSetLog(
            exerciseName: "Lat Pulldown",
            loadKg: 70,
            reps: 10,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let workout = WorkoutSession(startedAt: baseDate, durationMinutes: 35, sets: [set])

        let rows: [BedtimeDayFixture] = [
            .init(offset: 0, bedtime: 22.0, trained: true),
            .init(offset: 1, bedtime: 22.2, trained: true),
            .init(offset: 2, bedtime: 22.4, trained: true),
            .init(offset: 3, bedtime: 24.5, trained: true),
            .init(offset: 4, bedtime: 24.1, trained: false),
            .init(offset: 5, bedtime: 23.8, trained: false),
            .init(offset: 6, bedtime: 22.1, trained: false),
            .init(offset: 7, bedtime: 22.3, trained: true),
        ]

        let shuffled = rows.reversed().map { row in
            DailyHealthSnapshot(
                id: "2026-11-\(10 + row.offset)",
                day: baseDate.addingTimeInterval(Double(row.offset) * 86400),
                steps: 8000,
                activeEnergyKcal: 450,
                sleep: SleepRecord(durationHours: 7.0, bedtimeHour24: row.bedtime),
                workouts: row.trained ? [workout] : []
            )
        }

        let finding = try #require(
            CausalityCorrelationEngine(lateBedtimeThresholdHour24: 23.0, minimumSamplePairs: 6)
                .analyzeLateBedtimeGymSkip(snapshots: shuffled)
        )
        #expect(finding.sampleSize == 7)
        #expect(finding.effectDelta > 0.5)
    }

    @Test("AC-ANALYTICS-3: Regression - insufficient samples never fabricate a correlation finding")
    func insufficientSamplesReturnNil() {
        let baseDate = Date(timeIntervalSince1970: 1_760_000_000)
        let shortWindow = (0 ..< 4).map { idx in
            DailyHealthSnapshot(
                id: "2026-11-0\(idx + 1)",
                day: baseDate.addingTimeInterval(Double(idx) * 86400),
                steps: 5000,
                activeEnergyKcal: 300,
                sleep: SleepRecord(durationHours: 6.0, bedtimeHour24: idx % 2 == 0 ? 22.0 : 24.0)
            )
        }

        let engine = CausalityCorrelationEngine(lateBedtimeThresholdHour24: 23.0, minimumSamplePairs: 6)
        #expect(engine.analyzeLateBedtimeGymSkip(snapshots: shortWindow) == nil)
    }

    @Test("AC-ANALYTICS-4: Regression - equal skip rates across early and late nights produce nil")
    func noSignalReturnsNil() {
        let baseDate = Date(timeIntervalSince1970: 1_760_000_000)
        let snapshots = (0 ..< 10).map { idx in
            DailyHealthSnapshot(
                id: "2026-11-\(10 + idx)",
                day: baseDate.addingTimeInterval(Double(idx) * 86400),
                steps: 7000,
                activeEnergyKcal: 400,
                sleep: SleepRecord(durationHours: 7.0, bedtimeHour24: idx < 5 ? 22.0 : 24.0),
                workouts: []
            )
        }

        let engine = CausalityCorrelationEngine(lateBedtimeThresholdHour24: 23.0, minimumSamplePairs: 6)
        #expect(engine.analyzeLateBedtimeGymSkip(snapshots: snapshots) == nil)
    }
}
