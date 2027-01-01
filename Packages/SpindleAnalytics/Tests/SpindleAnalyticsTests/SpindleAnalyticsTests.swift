import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

private func makeSampleWorkout(day: Date, rir: Int = 2) throws -> WorkoutSession {
    let set = try ExerciseSetLog(
        exerciseName: "Pull-Up",
        loadKg: 80,
        reps: 8,
        rir: rir,
        mindMuscleConnection: 5,
        perceivedTension: 5
    )
    return WorkoutSession(startedAt: day, durationMinutes: 45, sets: [set])
}

@Suite("SpindleAnalytics Scoring & Causality Evals")
struct SpindleAnalyticsTests {
    @Test("AC-ANA-1: Late bedtime after 23:00 correlates with higher next-day gym skips")
    func detectsLateBedtimeGymSkipCorrelation() throws {
        let baseDate = Date(timeIntervalSince1970: 1_760_000_000)
        let workout = try makeSampleWorkout(day: baseDate)

        // 7 pairs: 5 early nights (1 next-day skip = 20%) vs 2 late nights (2 next-day skips = 100%).
        let pattern: [(bedtime: Double, trainedToday: Bool)] = [
            (22.5, true),
            (22.3, false),
            (22.4, true),
            (22.8, true),
            (23.8, true),
            (24.2, false),
            (22.5, false),
            (22.4, true),
        ]

        let snapshots = pattern.enumerated().map { idx, item in
            let day = baseDate.addingTimeInterval(Double(idx) * 86400)
            return DailyHealthSnapshot(
                id: "2026-11-\(10 + idx)",
                day: day,
                steps: 8500,
                activeEnergyKcal: 500,
                sleep: SleepRecord(
                    durationHours: item.bedtime <= 23 ? 7.8 : 6.0,
                    bedtimeHour24: item.bedtime
                ),
                mood: MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2),
                workouts: item.trainedToday ? [workout] : []
            )
        }

        let engine = CausalityCorrelationEngine(lateBedtimeThresholdHour24: 23.0, minimumSamplePairs: 6)
        let finding = try #require(engine.analyzeLateBedtimeGymSkip(snapshots: snapshots))

        #expect(finding.id == "late-bedtime-gym-skip")
        #expect(finding.sampleSize == 7)
        #expect(finding.effectDelta > 0.75)
        #expect(finding.effectDelta < 0.85)
    }

    @Test("AC-ANA-3: CausalityCorrelationEngine accepts exact 0.20 delta boundary")
    func detectsExactDeltaThresholdBoundary() throws {
        let baseDate = Date(timeIntervalSince1970: 1_760_000_000)
        let workout = try makeSampleWorkout(day: baseDate)

        // 10 pairs: 5 early (including exact 23.0 boundary; 1 next-day skip = 20%), 5 late (2 skips = 40%).
        let pattern: [(bedtime: Double, trainedToday: Bool)] = [
            (23.0, true),
            (22.0, false),
            (22.0, true),
            (22.0, true),
            (22.0, true),
            (24.0, true),
            (24.0, false),
            (24.0, true),
            (24.0, false),
            (24.0, true),
            (22.0, true),
        ]

        let snapshots = pattern.enumerated().map { idx, item in
            let day = baseDate.addingTimeInterval(Double(idx) * 86400)
            return DailyHealthSnapshot(
                id: "2026-11-\(10 + idx)",
                day: day,
                steps: 8000,
                activeEnergyKcal: 500,
                sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: item.bedtime),
                workouts: item.trainedToday ? [workout] : []
            )
        }

        let engine = CausalityCorrelationEngine()
        let finding = engine.analyzeLateBedtimeGymSkip(snapshots: snapshots)
        #expect(finding != nil)
        #expect(finding?.effectDelta == 0.20)
    }
}
