import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Training muscle progress")
struct TrainingMuscleProgressTests {
    private static func makeSet(
        _ name: String,
        _ kg: Double,
        _ reps: Int,
        _ rir: Int
    ) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: name,
            loadKg: kg,
            reps: reps,
            rir: rir,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
    }

    @Test("AC-5 Muscle deep dive isolates the matching working sets and shows exercise rows")
    func trainingMuscleDrillDown() throws {
        let sets = try [
            Self.makeSet("Bench Press", 60, 10, 3),
            Self.makeSet("Bench Press", 65, 8, 1),
            Self.makeSet("Squat", 90, 8, 2),
        ]
        let reference = Date(timeIntervalSince1970: 1_735_600_000)
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [WorkoutSession(
                startedAt: reference,
                durationMinutes: 45,
                sets: sets,
                isGymVisit: true
            )],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: reference,
            calendar: Calendar(identifier: .iso8601),
            trainingMuscle: .chest
        )
        let report = HistoricalAnalytics3DEngine.buildReport(lens: .training, range: .month, input: input)
        let history = HistoricalAnalytics3DEngine.trainingSlices(range: .month, input: input)
        #expect(history.first?.date == reference)
        #expect(history.flatMap(\.sets).map(\.loadKg) == [60, 65])
        #expect(report.rowLabels == ["Bench Press"])
        let bar = try #require(report.bars.first)
        #expect(bar.detail.contains("avg RIR 2.0"))
        #expect(bar.intensity == 0.6)
        #expect(report.scatterPoints.count == 2)
        #expect(report.kpis.first?.subtitle == "1 session")
        #expect(report.summaryInsight.hasPrefix("2 sets across 1 session (30D)."))
        #expect(report.trendSeries.first?.primaryValue == 1120)
        let progress = ProgressMilestones(input: input)
        #expect(progress.trainingDaysThisWeek == 1)
        let training = try #require(progress.tracks.first)
        #expect(training.earned == [1])
        #expect(training.remainingDays == 4)
        #expect(training.tierFraction == 0)
        #expect(progress.tracks.last?.remainingDays == 1)
    }

    @Test("AC-5 selected anatomy history excludes unrelated sessions and orders mixed sessions by date")
    func selectedMuscleHistory() throws {
        let now = Date(timeIntervalSince1970: 1_735_600_000)
        let squat = try Self.makeSet("Squat", 90, 8, 2)
        let first = try Self.makeSet("Bench Press", 45, 10, 3)
        let last = try Self.makeSet("Bench Press", 50, 8, 2)
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [
                WorkoutSession(startedAt: now, durationMinutes: 20, sets: [squat, last]),
                WorkoutSession(startedAt: now.addingTimeInterval(-3600), durationMinutes: 20, sets: [squat]),
                WorkoutSession(
                    startedAt: now.addingTimeInterval(-7200),
                    durationMinutes: 20,
                    sets: [first, squat]
                ),
            ],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: now,
            calendar: Calendar(identifier: .iso8601),
            trainingMuscle: .chest
        )
        let slices = HistoricalAnalytics3DEngine.trainingSlices(range: .month, input: input)
        #expect(slices.map(\.sets) == [[first], [last]])
    }

    @Test("AC-5 Muscle drill-down excludes unrelated and unclassified sets")
    func anatomyHistoryFiltersSelectedMuscle() throws {
        let sets = try [
            Self.makeSet("Bench Press", 60, 10, 2),
            Self.makeSet("Squat", 90, 8, 2),
            Self.makeSet("Uncatalogued movement", 20, 12, 3),
        ]
        let reference = Date(timeIntervalSince1970: 1_735_600_000)
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: [WorkoutSession(
                startedAt: reference,
                durationMinutes: 45,
                sets: sets,
                isGymVisit: true
            )],
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: reference,
            calendar: Calendar(identifier: .iso8601)
        )

        let history = HistoricalAnalytics3DEngine.trainingSlices(
            range: .month,
            input: input,
            muscle: .chest
        )

        #expect(history.flatMap(\.sets).map(\.exerciseName) == ["Bench Press"])
        let single = HistoricalAnalytics3DEngine.Input(
            workouts: input.workouts,
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            referenceDate: reference,
            calendar: Calendar(identifier: .iso8601),
            trainingMuscle: .chest
        )
        let singleReport = HistoricalAnalytics3DEngine.buildReport(
            lens: .training,
            range: .month,
            input: single
        )
        #expect(singleReport.summaryInsight.hasPrefix("1 set across 1 session (30D)."))
    }

    @Test("AC-5 Preview uses the chosen weigh-in and only an explicit weekly goal")
    func anatomyPreview() throws {
        let now = Date(timeIntervalSince1970: 1_735_600_000)
        let id = UUID()
        let manual = try BodyMeasurementReading(
            checkInID: id, kind: .weight, value: 80, recordedAt: now, source: .manualEntry
        )
        let chosen = try BodyMeasurementReading(
            checkInID: id, kind: .weight, value: 78, recordedAt: now, source: .appleHealth
        )
        let snapshot = MeasurementCheckInSnapshot(
            checkIns: [MeasurementCheckIn(id: id, scheduledAt: now, readings: [manual, chosen])],
            selections: [MeasurementReadingSelection(checkInID: id, kind: .weight, readingID: chosen.id)]
        )
        let goals = ProgressGoals(weightChangeKgPerWeek: -0.5)
        let preview = AnatomySnapshot(measurements: snapshot, goals: goals, through: now)
        #expect(preview.readings == [chosen])
        #expect(preview.weeklyGoalKg == 77.5)
        #expect(preview.illustrativeBodyFatContourMultiplier == nil)
        #expect(AnatomySnapshot(measurements: snapshot, goals: ProgressGoals(), through: now)
            .weeklyGoalKg == nil)
        let earlier = AnatomySnapshot(
            measurements: snapshot,
            goals: goals,
            through: now.addingTimeInterval(-1)
        )
        #expect(earlier.weeklyGoalKg == nil)
        #expect(earlier.readings.isEmpty)
        let tiny = try BodyMeasurementReading(
            checkInID: id, kind: .weight, value: 0.5, recordedAt: now, source: .manualEntry
        )
        let low = MeasurementCheckInSnapshot(checkIns: [
            MeasurementCheckIn(id: id, scheduledAt: now, readings: [tiny]),
        ])
        #expect(AnatomySnapshot(measurements: low, goals: goals, through: now).weeklyGoalKg == nil)
    }

    @Test("AC-5 Body-fat reading changes only the illustrative contour")
    func anatomyBodyFatContour() throws {
        let now = Date(timeIntervalSince1970: 1_735_600_000)
        let id = UUID()
        let bodyFat = try BodyMeasurementReading(
            checkInID: id,
            kind: .bodyFatPercent,
            value: 25,
            recordedAt: now,
            source: .manualEntry
        )
        let snapshot = MeasurementCheckInSnapshot(checkIns: [
            MeasurementCheckIn(id: id, scheduledAt: now, readings: [bodyFat]),
        ])

        let anatomy = AnatomySnapshot(measurements: snapshot, goals: ProgressGoals(), through: now)

        #expect(anatomy.illustrativeBodyFatContourMultiplier == 1.1)
        #expect(anatomy.weeklyGoalKg == nil)
    }

    @Test("AC-7 Waist comparison matches the selected age and sex cohort")
    func waistReferenceRequiresMatchingCohort() {
        let matched = BodyMetricPercentileReference.waistBand(
            valueCentimetres: 81,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        )
        #expect(matched?.band == .twentyFifthToFiftieth)
        #expect(matched?.sampleSize == 363)
        #expect(matched?.source == "NHANES 2017-2018")
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 81,
            ageBand: nil,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        ) == nil)
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 81,
            ageBand: .age20To29,
            sexCohort: nil,
            measurementProtocol: .nhanes2017To2018
        ) == nil)
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: .infinity,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        ) == nil)
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 81,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: nil
        ) == nil)
    }

    @Test("AC-7 Waist percentile bands respect the published cutoffs")
    func waistReferenceUsesPublishedPercentileBoundaries() {
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 75.1,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        )?.band == .belowTenth)
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 75.2,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        )?.band == .tenthToTwentyFifth)
        #expect(BodyMetricPercentileReference.waistBand(
            valueCentimetres: 120.6,
            ageBand: .age20To29,
            sexCohort: .male,
            measurementProtocol: .nhanes2017To2018
        )?.band == .aboveNinetieth)
    }
}
