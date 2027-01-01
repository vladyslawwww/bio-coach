import Foundation
import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("Training report")
struct TrainingReportTests {
    private static let now = Date(timeIntervalSince1970: 1_735_600_000)

    private static func report(muscle: MuscleGroup?) throws -> HistoricalAnalyticsLensReport {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        let workouts = try [(0.0, 60.0), (2, 50), (1, 55)].map { daysAgo, load in
            let set = try ExerciseSetLog(
                exerciseName: "Bench Press",
                loadKg: load,
                reps: 8,
                rir: 2,
                mindMuscleConnection: 4,
                perceivedTension: 4
            )
            return WorkoutSession(startedAt: now - daysAgo * 86400, durationMinutes: 45, sets: [set])
        }
        let input = HistoricalAnalytics3DEngine.Input(
            workouts: workouts,
            healthSnapshots: [],
            wellnessSnapshot: WellnessRoutineSnapshot(),
            measurements: MeasurementCheckInSnapshot(),
            cardio: [],
            referenceDate: now,
            calendar: calendar,
            trainingMuscle: muscle
        )
        return HistoricalAnalytics3DEngine.buildReport(lens: .training, range: .month, input: input)
    }

    @Test("The subtitle names what the rows are")
    func rowNames() throws {
        #expect(try Self.report(muscle: nil).sceneSubtitle.hasPrefix("Muscle Groups"))
        #expect(try Self.report(muscle: .chest).sceneSubtitle.hasPrefix("Exercises"))
    }

    @Test("Sets run from oldest to newest, whatever order the workouts arrive in")
    func setsInOrder() throws {
        let points = try Self.report(muscle: nil).scatterPoints
        #expect(points.map(\.axisX) == [0, 0.5, 1])
        #expect(points.map { $0.detail.prefix(7) } == ["50.0 kg", "55.0 kg", "60.0 kg"])
    }
}
