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
        #expect(report.trendSeries.first?.primaryValue == 1120)
        let progress = ProgressMilestones(input: input)
        #expect(progress.trainingDaysThisWeek == 1)
        let training = try #require(progress.tracks.first)
        #expect(training.earned == [1])
        #expect(training.remainingDays == 4)
        #expect(training.tierFraction == 0)
        #expect(progress.tracks.last?.remainingDays == 1)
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
}
