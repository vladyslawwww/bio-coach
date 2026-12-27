import BioCoachAnalytics
import BioCoachDomain
import Foundation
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

@Suite("BioCoachAnalytics Scoring & Causality Evals")
struct BioCoachAnalyticsTests {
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

    @Test("AC-ANA-2: PillarScoringEngine averages multi-day sleep, mood, steps, and 3-RIR boundaries")
    func computesFivePillarScoresAcrossMultiDayWindow() throws {
        let day1 = Date(timeIntervalSince1970: 1_760_000_000)
        let day2 = day1.addingTimeInterval(86400)
        let hardAtBoundary = try makeSampleWorkout(day: day1, rir: 3)

        let snap1 = DailyHealthSnapshot(
            id: "2026-11-27",
            day: day1,
            steps: 4000,
            activeEnergyKcal: 420,
            sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: 23.0),
            nutrition: DailyNutrition(
                caloriesKcal: 2400,
                proteinGrams: 170,
                carbsGrams: 250,
                fatGrams: 70,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 170
            ),
            mood: MoodCheckIn(moodScore: 3, energyScore: 3, stressScore: 3),
            workouts: [hardAtBoundary]
        )
        let snap2 = DailyHealthSnapshot(
            id: "2026-11-28",
            day: day2,
            steps: 4000,
            activeEnergyKcal: 420,
            sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: 23.0),
            nutrition: DailyNutrition(
                caloriesKcal: 2400,
                proteinGrams: 85,
                carbsGrams: 250,
                fatGrams: 70,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 170
            ),
            mood: MoodCheckIn(moodScore: 3, energyScore: 3, stressScore: 3),
            workouts: []
        )

        let engine = PillarScoringEngine(dailyStepGoal: 8000, targetWorkoutsPerWeek: 2)
        let scores = engine.score(window: [snap1, snap2])

        // Independent hand-checked expectations:
        // Longevity: steps 0.5*45 + sleep 1.0*55 = 78 (exact 23.0 bedtime counts as on-time)
        // Strength: RIR 3 hard set with 5/5 MMC and tension = 100
        // Consistency: 1/2 workouts (32.5) + 2/2 active days at exact 4000-step half-goal (35) = 68
        // Readiness: positive (3+3)/10=0.6 minus stress penalty (2/4)*0.3=0.15 => 45
        #expect(scores.longevity == 78)
        #expect(scores.strength == 100)
        #expect(scores.consistency == 68)
        #expect(scores.readiness == 45)
        #expect(scores.physique == 86)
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

    @Test("AC-1 (#56): Unmeasured steps and standing breaks do not count toward step scores")
    func excludesUnmeasuredStepsFromStepScoring() {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        let unmeasured = DailyHealthSnapshot(
            id: "2026-11-29",
            day: day,
            steps: 9000,
            activeEnergyKcal: 0,
            sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: 22.5),
            importedActivities: [
                ImportedActivity(
                    id: UUID(uuid: (56, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)),
                    activityKind: .standingBreak,
                    startedAt: day.addingTimeInterval(10 * 3600),
                    durationMinutes: 10,
                    source: .appleHealth
                ),
            ],
            hasMeasuredSteps: false
        )
        let engine = PillarScoringEngine(dailyStepGoal: 8000, targetWorkoutsPerWeek: 2)
        let scores = engine.score(window: [unmeasured])

        // Longevity: 0*45 (no eligible measured steps) + 1.0*55 (sleep) = 55
        // Consistency: 0 workouts + 0 active measured step days = 0
        #expect(scores.longevity == 55)
        #expect(scores.consistency == 0)
    }

    @Test("AC-1 (#58): Incomplete Fitatu nutrition does not alter Physique score")
    func excludesIncompleteNutritionFromPhysiqueScore() {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        let partial = DailyHealthSnapshot(
            id: "2026-11-30",
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: DailyNutrition(
                caloriesKcal: 400,
                proteinGrams: 180,
                carbsGrams: 20,
                fatGrams: 10,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 170,
                reportedFields: [.protein]
            )
        )
        let scores = PillarScoringEngine().score(window: [partial])

        // Incomplete nutrition falls back to 0.5 baseline protein adherence -> 0.5 * 55 = 28
        #expect(scores.physique == 28)
    }
}
