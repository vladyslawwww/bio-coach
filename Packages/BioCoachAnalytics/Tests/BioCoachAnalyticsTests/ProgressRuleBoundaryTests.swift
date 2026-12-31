import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Progress rules at their exact limits")
struct ProgressRuleBoundaryTests {
    private static let noon = Date(timeIntervalSince1970: 1_775_131_200) // 2026-04-02 12:00 UTC

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }

    private static func input(
        workouts: [WorkoutSession] = [],
        health: [DailyHealthSnapshot] = [],
        wellness: WellnessRoutineSnapshot = WellnessRoutineSnapshot(),
        checkIns: [MeasurementCheckIn] = []
    ) -> HistoricalAnalytics3DEngine.Input {
        HistoricalAnalytics3DEngine.Input(
            workouts: workouts,
            healthSnapshots: health,
            wellnessSnapshot: wellness,
            measurements: MeasurementCheckInSnapshot(checkIns: checkIns),
            referenceDate: noon,
            calendar: calendar
        )
    }

    private static func benchSet(reps: Int) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 50,
            reps: reps,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
    }

    private static func weighIn(
        _ kg: Double,
        daysAgo: Int,
        source: DataSourceKind
    ) throws -> MeasurementCheckIn {
        let id = UUID()
        let date = noon.addingTimeInterval(Double(-daysAgo) * 86400)
        let reading = try BodyMeasurementReading(
            checkInID: id,
            kind: .weight,
            value: kg,
            recordedAt: date,
            source: source
        )
        return MeasurementCheckIn(id: id, scheduledAt: date, readings: [reading])
    }

    @Test("Exactly 7.5 hours of sleep is optimal, and steps level with the average are not a decline")
    func sleepAndStepLimits() {
        let days = (0 ..< 3).map { index in
            let day = Self.noon.addingTimeInterval(Double(-index) * 86400)
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: Self.calendar),
                day: day,
                steps: 6000,
                activeEnergyKcal: 300,
                sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: 23)
            )
        }
        let snapshot = DailyMotivationSnapshot.build(input: Self.input(health: days), goals: ProgressGoals())
        #expect(snapshot.metric(id: "sleep")?.band == .optimal)
        #expect(snapshot.metric(id: "steps")?.isPositiveTrend == true)
    }

    @Test("A workout planned for later today does not restart a weekly routine")
    func laterTodayKeepsWeeklyWorkoutDue() throws {
        let later = Self.noon.addingTimeInterval(3600)
        let config = try DailyRoutineConfig.standard
            .updatingItem(id: RoutineItemKind.workoutOrMVS.rawValue, cadenceDays: 7)
        let evaluation = try DailyRoutineEvaluator.evaluate(
            archive: DailyRoutineArchive(config: config),
            input: Self.input(workouts: [
                WorkoutSession(startedAt: later, durationMinutes: 40, sets: [Self.benchSet(reps: 8)]),
            ])
        )
        #expect(evaluation.items.first { $0.item.kind == .workoutOrMVS }?.status == .due)
    }

    @Test("Whole training periods leave out the running one and a first week the range cuts into")
    func wholeTrainingPeriods() throws {
        func periods(_ range: AnalyticsTimeRange, day: Int) throws -> [String] {
            let noon = try #require(Self.calendar
                .date(from: DateComponents(year: 2026, month: 5, day: day, hour: 12)))
            let whole = HistoricalAnalytics3DEngine
                .wholeTrainingPeriods(range: range, referenceDate: noon, calendar: Self.calendar)
            return [whole.lowerBound, whole.upperBound]
                .map { DailyHealthSnapshot.dayIdentifier(for: $0, calendar: Self.calendar) }
        }
        #expect(try periods(.week, day: 13) == ["2026-05-07", "2026-05-13"])
        // 13 May 2026 is a Wednesday, and the month range then starts on Tuesday 14 April.
        #expect(try periods(.month, day: 13) == ["2026-04-20", "2026-05-11"])
        // From Tuesday 12 May it starts on Monday 13 April, so that week is whole.
        #expect(try periods(.month, day: 12) == ["2026-04-13", "2026-05-11"])
        let all = HistoricalAnalytics3DEngine
            .wholeTrainingPeriods(range: .all, referenceDate: Self.noon, calendar: Self.calendar)
        #expect(all.lowerBound == .distantPast)
    }

    @Test("A clock change at midnight does not drop a whole week")
    func wholeWeekAfterClockChange() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Santiago"))
        calendar.firstWeekday = 1
        let noon = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 8, hour: 12)))
        let whole = HistoricalAnalytics3DEngine
            .wholeTrainingPeriods(range: .month, referenceDate: noon, calendar: calendar)
        #expect(whole.lowerBound == calendar.startOfDay(for: whole.lowerBound))
    }

    @Test("Tonnage adds up every working set")
    func tonnageAddsSets() throws {
        let workout = try WorkoutSession(
            startedAt: Self.noon,
            durationMinutes: 40,
            sets: [Self.benchSet(reps: 10), Self.benchSet(reps: 6)]
        )
        let report = HistoricalAnalytics3DEngine.buildReport(
            lens: .training,
            range: .month,
            input: Self.input(workouts: [workout])
        )
        #expect(report.kpis.first { $0.id == "train-volume" }?.value == "800 kg")
    }

    @Test("Two weigh-ins one day apart are enough for a weekly rate")
    func weeklyRateAfterOneDay() throws {
        let report = try HistoricalAnalytics3DEngine.buildReport(
            lens: .body,
            range: .month,
            input: Self.input(checkIns: [
                Self.weighIn(80, daysAgo: 1, source: .manualEntry),
                Self.weighIn(80, daysAgo: 0, source: .manualEntry),
            ])
        )
        #expect(report.kpis.first { $0.id == "body-trend" }?.subtitle == "+0.00 kg/wk")
    }

    @Test("Imported weigh-ins do not count as body check-in days")
    func importedWeighInsDoNotCount() throws {
        let progress = try ProgressMilestones(input: Self.input(checkIns: [
            Self.weighIn(80, daysAgo: 0, source: .manualEntry),
            Self.weighIn(80, daysAgo: 1, source: .appleHealth),
            Self.weighIn(80, daysAgo: 2, source: .appleHealth),
        ]))
        #expect(progress.tracks.first { $0.id == "body" }?.count == 1)
    }

    @Test("A paused day with nothing done is protected but is not a full sweep")
    func pausedDayIsNotFullSweep() {
        let pause = RoutinePause(
            id: UUID(),
            startDate: Self.noon.addingTimeInterval(-86400),
            endDate: Self.noon,
            endedAt: nil
        )
        let month = PillarCalendarEngine.month(
            containing: Self.noon,
            input: Self.input(wellness: WellnessRoutineSnapshot(routinePause: pause))
        )
        #expect(month.days.contains { $0.pillars.allSatisfy { $0.status == .protected } })
        #expect(month.fullSweepDays == 0)
    }
}
