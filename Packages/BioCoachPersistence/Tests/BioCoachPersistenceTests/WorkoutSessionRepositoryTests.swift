import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Workout session repository")
struct WorkoutSessionRepositoryTests {
    private func makeSession(
        id: UUID = UUID(),
        day: TimeInterval,
        loadKg: Double = 100
    ) throws -> WorkoutSession {
        let set = try ExerciseSetLog(
            exerciseName: "Back Squat",
            loadKg: loadKg,
            reps: 8,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        return WorkoutSession(
            id: id,
            startedAt: Date(timeIntervalSince1970: day),
            durationMinutes: 45,
            sets: [set]
        )
    }

    @Test("upsert, fetch, update, and delete round trip keeps history sorted")
    func roundTripUpdateAndDelete() async throws {
        let repository = InMemoryWorkoutSessionRepository()
        let first = try makeSession(day: 1_760_000_000, loadKg: 100)
        let second = try makeSession(day: 1_760_100_000, loadKg: 110)

        try await repository.upsert(second)
        try await repository.upsert(first)
        let all = try await repository.fetchAll()
        #expect(all.map(\.id) == [first.id, second.id])

        let updated = try makeSession(id: first.id, day: 1_760_000_000, loadKg: 105)
        try await repository.upsert(updated)
        let fetched = try await repository.fetch(id: first.id)
        #expect(fetched == updated)
        let afterUpdate = try await repository.fetchAll()
        #expect(afterUpdate.count == 2)

        try await repository.delete(id: first.id)
        let deleted = try await repository.fetch(id: first.id)
        #expect(deleted == nil)
        let remaining = try await repository.fetchAll()
        #expect(remaining.map(\.id) == [second.id])
    }

    @Test("AC-2: Disk history survives a new repository and replaces the same session")
    func persistsAcrossRepositoryInstances() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let file = directory.appending(path: "workouts.json")
        let original = try makeSession(day: 1_760_000_000)
        let revision = try makeSession(id: original.id, day: 1_760_000_000, loadKg: 102.5)
        let writer = FileWorkoutSessionRepository(file: file)

        try await writer.upsert(original)
        try await writer.upsert(revision)
        let reopened = FileWorkoutSessionRepository(file: file)
        #expect(try await reopened.fetchAll() == [revision])

        try await reopened.delete(id: revision.id)
        #expect(try await FileWorkoutSessionRepository(file: file).fetchAll().isEmpty)
        try FileManager.default.removeItem(at: directory)
    }

    @Test("initial sessions are available without a write")
    func seedsInitialSessions() async throws {
        let seeded = try makeSession(day: 1_760_000_000)
        let repository = InMemoryWorkoutSessionRepository(initial: [seeded])

        let fetched = try await repository.fetch(id: seeded.id)
        #expect(fetched == seeded)
    }
}
