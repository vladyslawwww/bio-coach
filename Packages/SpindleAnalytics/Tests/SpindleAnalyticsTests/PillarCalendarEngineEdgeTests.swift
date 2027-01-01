import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("PillarCalendarEngine edge cases")
struct PillarCalendarEngineEdgeTests {
    private static func utcCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return cal
    }

    @Test("Handles extreme nutrition values without trapping and ignores same-day future workouts")
    func extremeNutritionAndSameDayFutureWorkout() throws {
        let cal = Self.utcCalendar()
        let morning = try #require(cal.date(from: DateComponents(year: 2026, month: 5, day: 10, hour: 8)))
        let evening = try #require(cal.date(from: DateComponents(year: 2026, month: 5, day: 10, hour: 18)))
        let set = try ExerciseSetLog(
            exerciseName: "Deadlift",
            loadKg: 140,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let extremeSnap = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: morning, calendar: cal),
            day: morning,
            steps: 8000,
            activeEnergyKcal: 400,
            sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: 22.5),
            nutrition: DailyNutrition(
                caloriesKcal: 2200,
                proteinGrams: 1e30,
                carbsGrams: 200,
                fatGrams: 60,
                targetCaloriesKcal: 2300,
                targetProteinGrams: 1e30
            ),
            mood: MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2)
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [WorkoutSession(startedAt: evening, durationMinutes: 45, sets: [set])],
            healthSnapshots: [extremeSnap],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: morning,
            calendar: cal
        )
        let day = PillarCalendarEngine.range(from: morning, to: morning, input: input)[0]
        #expect(day.detail(for: .physique)?.status == .met)
        #expect(day.detail(for: .physique)?.progress.isFinite == true)
        #expect(day.detail(for: .strength)?.status == .open)
    }

    @Test("Half of daily step goal satisfies the steps consistency habit at the exact boundary")
    func halfDailyStepGoalBoundary() throws {
        let cal = Self.utcCalendar()
        let dayDate = try #require(cal.date(from: DateComponents(year: 2026, month: 5, day: 12, hour: 12)))
        let halfStepSnap = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: dayDate, calendar: cal),
            day: dayDate,
            steps: 4000,
            activeEnergyKcal: 200
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [halfStepSnap],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: dayDate,
            calendar: cal
        )
        let day = PillarCalendarEngine.range(from: dayDate, to: dayDate, input: input)[0]
        #expect(day.detail(for: .longevity)?.status == .partial)
        #expect(day.detail(for: .longevity)?.progress == 0.5)
        #expect(day.detail(for: .consistency)?.status == .partial)
        #expect(day.detail(for: .consistency)?.actualSummary == "1 habit logged")
    }

    @Test(
        "Full sleep meets longevity from exactly three quarters of the step goal",
        arguments: [(6000, PillarGoalStatus.met), (5999, .partial)]
    )
    func sleepWithThreeQuarterSteps(steps: Int, expected: PillarGoalStatus) throws {
        let cal = Self.utcCalendar()
        let dayDate = try #require(cal.date(from: DateComponents(year: 2026, month: 5, day: 12, hour: 12)))
        let snap = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: dayDate, calendar: cal),
            day: dayDate,
            steps: steps,
            activeEnergyKcal: 200,
            sleep: SleepRecord(durationHours: 9, bedtimeHour24: 22.5)
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [snap],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: dayDate,
            calendar: cal
        )
        let day = PillarCalendarEngine.range(from: dayDate, to: dayDate, input: input)[0]
        #expect(day.detail(for: .longevity)?.status == expected)
    }

    @Test("Training 3D bars normalize heights by dividing by the maximum working set count")
    func trainingBarsNormalizeHeightsWithinUnitRange() throws {
        let cal = Self.utcCalendar()
        let now = Date(timeIntervalSince1970: 1_735_600_000)
        let chestSet = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4,
            muscleGroup: .chest
        )
        let backSet = try ExerciseSetLog(
            exerciseName: "Barbell Row",
            loadKg: 70,
            reps: 10,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4,
            muscleGroup: .upperBack
        )
        let session = WorkoutSession(
            startedAt: now,
            durationMinutes: 45,
            sets: [chestSet, chestSet, chestSet, chestSet, backSet, backSet]
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [session],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: now,
            calendar: cal
        )
        let report = HistoricalAnalytics3DEngine.buildReport(lens: .training, range: .week, input: input)
        #expect(report.bars.count == 2)
        #expect(report.bars.allSatisfy { $0.normalizedHeight > 0 && $0.normalizedHeight <= 1.0 })
        #expect(report.bars.contains { abs($0.normalizedHeight - 0.5) < 0.001 })
    }

    @Test("Routine pause protects the exact inclusive end date")
    func routinePauseProtectsInclusiveEndDate() throws {
        let cal = Self.utcCalendar()
        let start = try #require(cal.date(from: DateComponents(year: 2026, month: 5, day: 10, hour: 0)))
        let end = try #require(cal.date(from: DateComponents(year: 2026, month: 5, day: 12, hour: 0)))
        let pause = try RoutinePause(firstDay: start, lastDay: end)
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(routinePauses: [pause]),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: end,
            calendar: cal
        )
        let days = PillarCalendarEngine.range(from: start, to: end, input: input)
        #expect(days.last?.protectedCount == 5)
    }

    @Test("Reaching the weekly training goal exactly protects the next rest day", arguments: [3, 4])
    func restAfterWeeklyGoal(goal: Int) throws {
        let cal = Self.utcCalendar()
        let monday = try #require(cal.date(from: DateComponents(year: 2026, month: 5, day: 11, hour: 12)))
        let set = try ExerciseSetLog(
            exerciseName: "Squat", loadKg: 80, reps: 5, rir: 2, mindMuscleConnection: 3, perceivedTension: 3
        )
        let thursday = monday + 3 * 86400
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: (0 ..< 3).map {
                WorkoutSession(
                    startedAt: monday + Double($0) * 86400,
                    durationMinutes: 45,
                    sets: [set, set, set]
                )
            },
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: thursday,
            calendar: cal
        )
        let thresholds = try PillarGoalThresholds(weeklyWorkoutTarget: goal)
        let day = PillarCalendarEngine.range(
            from: thursday, to: thursday, input: input, thresholds: thresholds
        )[0]
        #expect(day.detail(for: .strength)?.actualSummary.hasPrefix("Rest day") == (goal == 3))
    }

    @Test("Exact half protein target earns partial physique status")
    func halfProteinTargetBoundaryEarnsPartial() throws {
        let cal = Self.utcCalendar()
        let dayDate = try #require(cal.date(from: DateComponents(year: 2026, month: 5, day: 14, hour: 12)))
        let halfProteinSnap = DailyHealthSnapshot(
            id: DailyHealthSnapshot.dayIdentifier(for: dayDate, calendar: cal),
            day: dayDate,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: DailyNutrition(
                caloriesKcal: 1800,
                proteinGrams: 100,
                carbsGrams: 200,
                fatGrams: 60,
                targetCaloriesKcal: 2200,
                targetProteinGrams: 200
            )
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [],
            healthSnapshots: [halfProteinSnap],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: dayDate,
            calendar: cal
        )
        let day = PillarCalendarEngine.range(from: dayDate, to: dayDate, input: input)[0]
        #expect(day.detail(for: .physique)?.status == .partial)
    }

    @Test("An unfinished strength day reports the share of required sets logged")
    func unfinishedStrengthProgress() throws {
        let cal = Self.utcCalendar()
        let day = try #require(cal.date(from: DateComponents(year: 2026, month: 5, day: 14, hour: 12)))
        let set = try ExerciseSetLog(
            exerciseName: "Squat",
            loadKg: 100,
            reps: 5,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [WorkoutSession(startedAt: day, durationMinutes: 20, sets: [set])],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: day,
            calendar: cal
        )
        let thresholds = try PillarGoalThresholds(minimumStrengthWorkingSets: 4)
        let days = PillarCalendarEngine.range(from: day, to: day, input: input, thresholds: thresholds)
        let detail = days[0].detail(for: .strength)
        #expect(detail?.status == .open)
        #expect(detail?.progress == 0.25)
    }
}
