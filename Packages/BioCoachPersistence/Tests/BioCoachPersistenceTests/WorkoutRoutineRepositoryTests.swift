import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Workout routine repository persistence")
struct WorkoutRoutineRepositoryTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("Saves, updates, reloads, and deletes routines atomically on disk")
    func fileRepositoryRoundTrip() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("bio-coach-routines-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("routines.json")
        let repo = FileWorkoutRoutineRepository(file: file)

        let push = WorkoutRoutine(
            name: "Push",
            exercises: [
                WorkoutRoutineExercise(
                    exerciseName: "Incline Dumbbell Press",
                    defaultSets: 3,
                    defaultReps: 10
                ),
            ],
            updatedAt: fixedDate
        )
        try await repo.save(push)

        let reopened = FileWorkoutRoutineRepository(file: file)
        let loaded = try await reopened.loadAll()
        #expect(loaded == [push])

        let renamed = WorkoutRoutine(
            id: push.id,
            name: "Push A",
            exercises: push.exercises,
            updatedAt: fixedDate.addingTimeInterval(60)
        )
        try await reopened.save(renamed)
        #expect(try await reopened.loadAll().map(\.name) == ["Push A"])

        try await reopened.delete(id: push.id)
        #expect(try await reopened.loadAll().isEmpty)
    }
}
