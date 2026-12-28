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
            Self.makeSet("Bench Press", 60, 10, 2),
            Self.makeSet("Bench Press", 65, 8, 2),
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
        #expect(report.scatterPoints.count == 2)
        #expect(report.trendSeries.first?.primaryValue == 1120)
        #expect(ProgressMilestones(input: input).trainingDaysThisWeek == 1)
    }
}
