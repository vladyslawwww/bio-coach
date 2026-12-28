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

    @Test("Muscle deep dive isolates the matching working sets and shows exercise rows")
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
}
