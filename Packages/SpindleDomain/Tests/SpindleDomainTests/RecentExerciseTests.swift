import Foundation
import SpindleDomain
import Testing

@Suite("Exercises to pick up where they were left")
struct RecentExerciseTests {
    private func set(_ name: String, _ load: Double, isWarmup: Bool = false) throws -> ExerciseSetLog {
        try ExerciseSetLog(
            exerciseName: name,
            loadKg: load,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 3,
            perceivedTension: 3,
            isWarmup: isWarmup
        )
    }

    private func session(_ day: Double, _ sets: [ExerciseSetLog]) -> WorkoutSession {
        WorkoutSession(
            startedAt: Date(timeIntervalSince1970: day * 86400), durationMinutes: 30, sets: sets
        )
    }

    @Test("Newest first, each once, with the last working set")
    func order() throws {
        let sessions = try [
            session(1, [set("Squat", 100), set("bench press", 50)]),
            session(2, [
                set("Bench Press", 20, isWarmup: true),
                set("Bench Press", 60),
                set("Bench Press", 65),
                set("Row", 40),
                set("Row", 20, isWarmup: true),
            ]),
        ]
        let recent = sessions.recentExercises(limit: 10)
        #expect(recent.map(\.name) == ["Row", "Bench Press", "Squat"])
        #expect(recent.map(\.loadKg) == [40, 65, 100])
        #expect(sessions.recentExercises(limit: 2).map(\.name) == ["Row", "Bench Press"])
        #expect(sessions.recentExercises(limit: 0).isEmpty)
    }
}
