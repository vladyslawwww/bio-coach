import BioCoachAnalytics
import BioCoachDomain
import Foundation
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

    @Test("Handles empty snapshots safely without division by zero")
    func handlesEmptyDataGracefully() {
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
        #expect(!snapshot.motivationDetail.contains("Caffeine trending up"))
    }

    @Test("Includes boundary 14-day workout and rejects zero-width wind-down window")
    func boundaryProactiveAndWindDownChecks() throws {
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
        let report = ProactiveCoachEngine.analyzeProgress(sessions: [session], now: now)
        #expect(report.sessionsLast14Days == 1)

        let windDown = DateInterval(start: now, duration: 3600)
        let activity = PlannedActivityBlock(
            activityKind: .walk,
            startDate: now.addingTimeInterval(600),
            endDate: now.addingTimeInterval(2400)
        )
        let plan = SleepWindDownPlanner().plan(
            sleep: SleepRecord(durationHours: 6.0, bedtimeHour24: 23.5),
            windDown: windDown,
            activities: [activity],
            busy: [],
            earliestStart: windDown.start
        )
        #expect(plan == nil)
    }

    @Test("Scores workout-only days and deduplicates merged sessions by ID")
    func scoresWorkoutOnlyAndPartiallyPopulatedDays() throws {
        let cal = utcCalendar
        let reference = Date(timeIntervalSince1970: 1_765_411_200)
        let set = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 8,
            rir: 1,
            mindMuscleConnection: 4,
            perceivedTension: 4,
            muscleGroup: .chest
        )
        let first = WorkoutSession(startedAt: reference, durationMinutes: 45, sets: [set])
        let second = WorkoutSession(
            startedAt: reference.addingTimeInterval(-86400),
            durationMinutes: 40,
            sets: [set]
        )
        let workoutOnly = buildMotivation(
            workouts: [first, second],
            snapshots: [],
            reference: reference,
            calendar: cal
        )
        #expect(workoutOnly.scores.strength > 0)
        #expect(workoutOnly.scores.consistency > 0)

        let todayID = DailyHealthSnapshot.dayIdentifier(for: reference, calendar: cal)
        let partialSnap = DailyHealthSnapshot(
            id: todayID,
            day: reference,
            steps: 9000,
            activeEnergyKcal: 500,
            workouts: [first]
        )
        let merged = buildMotivation(
            workouts: [first, second],
            snapshots: [partialSnap],
            reference: reference,
            calendar: cal
        )
        #expect(merged.scores.strength > 0)
        #expect(merged.scores.consistency >= workoutOnly.scores.consistency)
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
