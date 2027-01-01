import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Daily motivation snapshot and metric directionality")
struct DailyMotivationSnapshotTests {
    private var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return cal
    }

    @Test("Evaluates higher-is-better vs lower-is-better metrics and computes motivating summary")
    func evaluatesMetricDirectionalityAndScores() {
        let cal = utcCalendar
        let reference = Date(timeIntervalSince1970: 1_765_411_200)
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: sampleWeekSnapshots(reference: reference, calendar: cal),
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: reference,
            calendar: cal
        )
        let snapshot = DailyMotivationSnapshot.build(
            input: input,
            goals: ProgressGoals(workoutDaysPerWeek: 4)
        )

        #expect(snapshot.scores.overall > 50)
        let hrv = snapshot.metric(id: "hrv")
        #expect(hrv?.directionality == .higherIsBetter)
        #expect(hrv?.band == .optimal)
        #expect(hrv?.isPositiveTrend == true)

        let rhr = snapshot.metric(id: "rhr")
        #expect(rhr?.directionality == .lowerIsBetter)
        #expect(rhr?.band == .optimal)
        #expect(rhr?.isPositiveTrend == true)

        let steps = snapshot.metric(id: "steps")
        #expect(steps?.band == .optimal)
        #expect(steps?.isPositiveTrend == true)
    }

    @Test("Sleep bands include their lower limits", arguments: [
        (7.5, MetricHealthBand.optimal), (7.4, .steady), (6.5, .steady), (6.4, .needsFocus),
    ])
    func sleepBands(hours: Double, band: MetricHealthBand) {
        let now = Date(timeIntervalSince1970: 1_765_411_200)
        let today = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: now, calendar: utcCalendar),
            day: now,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: SleepRecord(durationHours: hours, bedtimeHour24: 22.5)
        )
        let snapshot = DailyMotivationSnapshot.build(
            input: HistoricalAnalytics3DEngine.Input(
                workouts: [],
                healthSnapshots: [today],
                wellnessSnapshot: WellnessRoutineSnapshot(),
                measurements: MeasurementCheckInSnapshot(),
                referenceDate: now,
                calendar: utcCalendar
            ),
            goals: ProgressGoals()
        )
        #expect(snapshot.metric(id: "sleep")?.band == band)
        #expect(snapshot.metric(id: "sleep")?.isPositiveTrend == true)
    }

    @Test("Handles empty snapshots safely without division by zero")
    func handlesEmptyDataGracefully() throws {
        let reference = Date(timeIntervalSince1970: 1_765_411_200)
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: reference,
            calendar: utcCalendar
        )
        let snapshot = DailyMotivationSnapshot.build(input: input, goals: ProgressGoals())

        #expect(snapshot.scores.overall == 0)
        #expect(snapshot.metric(id: "steps")?.band == .noData)
        #expect(snapshot.metric(id: "sleep")?.band == .noData)
        #expect(snapshot.metric(id: "rhr")?.directionality == .lowerIsBetter)
        #expect(snapshot.metric(id: "caffeine")?.band == .optimal)
        #expect(!snapshot.motivationDetail.contains("Caffeine trending up"))

        let steadyCaffeine = try CaffeineIntakeLog(
            milligrams: 150,
            source: .espresso,
            loggedAt: reference
        )
        let steadySnap = DailyMotivationSnapshot.build(
            input: HistoricalAnalytics3DEngine.Input(
                workouts: [],
                healthSnapshots: [],
                wellnessSnapshot: WellnessRoutineSnapshot(caffeineLogs: [steadyCaffeine]),
                measurements: MeasurementCheckInSnapshot(),
                referenceDate: reference,
                calendar: utcCalendar
            ),
            goals: ProgressGoals()
        )
        #expect(steadySnap.metric(id: "caffeine")?.band == .steady)
    }

    @Test("Includes a workout exactly fourteen days old")
    func boundaryProactiveCheck() throws {
        let now = Date(timeIntervalSince1970: 1_765_411_200)
        let exact14DaysAgo = now.addingTimeInterval(-14 * 86400)
        let set = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 100,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4,
            muscleGroup: .quads
        )
        let session = WorkoutSession(
            startedAt: exact14DaysAgo,
            durationMinutes: 45,
            sets: [set]
        )
        let nowSession = WorkoutSession(startedAt: now, durationMinutes: 30, sets: [set])
        let report = ProactiveCoachEngine.analyzeProgress(sessions: [session, nowSession], now: now)
        #expect(report.sessionsLast14Days == 2)
    }

    @Test("Scores workout-only days without diluting measured step averages")
    func workoutOnlyDayDoesNotDiluteMeasuredSteps() throws {
        let cal = utcCalendar
        let reference = Date(timeIntervalSince1970: 1_765_411_200)
        let highSet = try makeTestSet(name: "Bench Press", rir: 1, quality: 5)
        let first = WorkoutSession(startedAt: reference, durationMinutes: 45, sets: [highSet])
        let priorDay = WorkoutSession(
            startedAt: reference.addingTimeInterval(-86400),
            durationMinutes: 40,
            sets: [highSet]
        )
        let todayID = DailyHealthSnapshot.dayIdentifier(for: reference, calendar: cal)
        let measured = DailyHealthSnapshot(
            id: todayID,
            day: reference,
            steps: 9000,
            activeEnergyKcal: 500,
            workouts: [first]
        )
        let baseline = buildMotivation(
            workouts: [],
            snapshots: [measured],
            reference: reference,
            calendar: cal
        )
        let withWorkout = buildMotivation(
            workouts: [first, priorDay],
            snapshots: [measured],
            reference: reference,
            calendar: cal
        )
        #expect(withWorkout.scores.longevity == baseline.scores.longevity)
        #expect(withWorkout.scores.consistency > baseline.scores.consistency)
    }

    @Test("Deduplicates merged same-day sessions with different set quality")
    func deduplicatesMergedSameDaySessions() throws {
        let cal = utcCalendar
        let reference = Date(timeIntervalSince1970: 1_765_411_200)
        let first = try WorkoutSession(
            startedAt: reference,
            durationMinutes: 45,
            sets: [makeTestSet(name: "Bench Press", rir: 1, quality: 5)]
        )
        let second = try WorkoutSession(
            startedAt: reference,
            durationMinutes: 20,
            sets: [makeTestSet(name: "Lateral Raise", rir: 4, quality: 2)]
        )
        let todayID = DailyHealthSnapshot.dayIdentifier(for: reference, calendar: cal)
        let partial = DailyHealthSnapshot(
            id: todayID,
            day: reference,
            steps: 9000,
            activeEnergyKcal: 500,
            workouts: [first]
        )
        let canonicalSnap = DailyHealthSnapshot(
            id: todayID,
            day: reference,
            steps: 9000,
            activeEnergyKcal: 500,
            workouts: [first, second]
        )
        let merged = buildMotivation(
            workouts: [first, second],
            snapshots: [partial],
            reference: reference,
            calendar: cal
        )
        let canonical = buildMotivation(
            workouts: [],
            snapshots: [canonicalSnap],
            reference: reference,
            calendar: cal
        )
        #expect(merged.scores == canonical.scores)
    }

    private func makeTestSet(name: String, rir: Int, quality: Int) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: name,
            loadKg: 80,
            reps: 8,
            rir: rir,
            mindMuscleConnection: quality,
            perceivedTension: quality,
            muscleGroup: .chest
        )
    }

    private func buildMotivation(
        workouts: [WorkoutSession],
        snapshots: [DailyHealthSnapshot],
        reference: Date,
        calendar: Calendar
    ) -> DailyMotivationSnapshot {
        DailyMotivationSnapshot.build(
            input: HistoricalAnalytics3DEngine.Input(
                workouts: workouts,
                healthSnapshots: snapshots,
                wellnessSnapshot: WellnessRoutineSnapshot(),
                measurements: MeasurementCheckInSnapshot(),
                referenceDate: reference,
                calendar: calendar
            ),
            goals: ProgressGoals(workoutDaysPerWeek: 4)
        )
    }

    private func sampleWeekSnapshots(reference: Date, calendar: Calendar) -> [DailyHealthSnapshot] {
        (-6 ... 0).map { offset in
            let day = calendar.date(byAdding: .day, value: offset, to: reference) ?? reference
            let isToday = offset == 0
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: calendar),
                day: day,
                steps: isToday ? 10500 : 8000,
                activeEnergyKcal: isToday ? 580 : 450,
                sleep: SleepRecord(durationHours: isToday ? 8.1 : 7.4, bedtimeHour24: 22.5),
                nutrition: DailyNutrition(
                    caloriesKcal: 2150,
                    proteinGrams: 175,
                    carbsGrams: 210,
                    fatGrams: 65,
                    targetCaloriesKcal: 2200,
                    targetProteinGrams: 170
                ),
                mood: MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2),
                heart: HeartMetrics(
                    restingHeartRateBpm: isToday ? 54 : 58,
                    hrvMilliseconds: isToday ? 62 : 52
                )
            )
        }
    }
}

extension DailyMotivationSnapshotTests {
    @Test("A workout on the weekly target marks that goal complete")
    func exactWorkoutGoalIsComplete() throws {
        let reference = Date(timeIntervalSince1970: 1_765_411_200)
        let set = try makeTestSet(name: "Bench Press", rir: 1, quality: 4)
        let workout = WorkoutSession(startedAt: reference, durationMinutes: 30, sets: [set])
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [workout],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: reference,
            calendar: utcCalendar
        )
        let snapshot = DailyMotivationSnapshot.build(
            input: input,
            goals: ProgressGoals(workoutDaysPerWeek: 1)
        )
        #expect(snapshot.weeklyWorkoutsCompleted == 1)
        #expect(snapshot.motivationHeadline == "Weekly training goal complete")
    }

    @Test("Sums multiple hydration logs on reference day into positive bottle count")
    func sumsHydrationBottlesForToday() throws {
        let cal = utcCalendar
        let reference = Date(timeIntervalSince1970: 1_765_411_200)
        let log1 = try WaterIntakeLog(
            amountMillilitres: 750,
            loggedAt: reference,
            entryKind: .configuredBottle
        )
        let log2 = try WaterIntakeLog(
            amountMillilitres: 750,
            loggedAt: reference.addingTimeInterval(3600),
            entryKind: .configuredBottle
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(waterLogs: [log1, log2]),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: reference,
            calendar: cal
        )
        #expect(DailyMotivationSnapshot.build(input: input, goals: ProgressGoals()).hydrationBottles == 2.0)

        let burnDay = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: reference, calendar: cal),
            day: reference,
            steps: 0,
            activeEnergyKcal: 450
        )
        let burnSnapshot = buildMotivation(
            workouts: [],
            snapshots: [burnDay],
            reference: reference,
            calendar: cal
        )
        #expect(burnSnapshot.metric(id: "activeEnergy")?.band == .optimal)
    }

    @Test("Active burn at 250 kcal is steady and exact caffeine cap stays within range")
    func exactDailyMetricBoundaries() throws {
        let cal = utcCalendar
        let reference = Date(timeIntervalSince1970: 1_765_411_200)
        let log = try CaffeineIntakeLog(milligrams: 400, source: .espresso, loggedAt: reference)
        let day = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: reference, calendar: cal),
            day: reference,
            steps: 8000,
            activeEnergyKcal: 250
        )
        let snapshot = DailyMotivationSnapshot.build(
            input: HistoricalAnalytics3DEngine.Input(
                workouts: [],
                healthSnapshots: [day],
                wellnessSnapshot: WellnessRoutineSnapshot(caffeineLogs: [log]),
                measurements: MeasurementCheckInSnapshot(),
                referenceDate: reference,
                calendar: cal
            ),
            goals: ProgressGoals()
        )
        #expect(snapshot.metric(id: "activeEnergy")?.band == .steady)
        #expect(snapshot.metric(id: "steps")?.deltaText == "no change")
        #expect(snapshot.metric(id: "caffeine")?.deltaText == "Within cap")
        #expect(snapshot.metric(id: "caffeine")?.isPositiveTrend == true)
    }
}
