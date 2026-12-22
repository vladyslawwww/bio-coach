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

    @Test("AC-2: Disk history survives reopen, sorts reverse-inserted sessions, and cleans up")
    func persistsAcrossRepositoryInstances() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer {
            if FileManager.default.fileExists(atPath: directory.path) {
                try? FileManager.default.removeItem(at: directory)
            }
        }
        let file = directory.appending(path: "workouts.json")
        let lowID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let highID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        let earliest = try makeSession(day: 1_760_000_000, loadKg: 95)
        let tieLow = try makeSession(id: lowID, day: 1_760_100_000, loadKg: 100)
        let tieHigh = try makeSession(id: highID, day: 1_760_100_000, loadKg: 105)
        let latestOriginal = try makeSession(day: 1_760_200_000, loadKg: 110)
        let latestRevision = try makeSession(id: latestOriginal.id, day: 1_760_200_000, loadKg: 112.5)
        let writer = FileWorkoutSessionRepository(file: file)

        try await writer.upsert(latestOriginal)
        try await writer.upsert(tieHigh)
        try await writer.upsert(tieLow)
        try await writer.upsert(earliest)
        try await writer.upsert(latestRevision)

        let reopened = FileWorkoutSessionRepository(file: file)
        #expect(try await reopened.fetchAll() == [earliest, tieLow, tieHigh, latestRevision])

        try await reopened.delete(id: latestRevision.id)
        #expect(
            try await FileWorkoutSessionRepository(file: file).fetchAll()
                == [earliest, tieLow, tieHigh]
        )
    }

    @Test("AC-3: Disk training plan repository persists and clears saved snapshots")
    func persistsTrainingPlanAcrossInstances() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer {
            if FileManager.default.fileExists(atPath: directory.path) {
                try? FileManager.default.removeItem(at: directory)
            }
        }
        let file = directory.appending(path: "training-plan.json")
        let sessionID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000099"))
        let snapshot = TrainingPlanSnapshot(
            lastSessionID: sessionID,
            feedback: TrainingRecoveryFeedback(soreness: 5, energy: 1),
            recommendation: TrainingRecommendation(
                exerciseName: "Back Squat",
                action: .deload,
                target: TrainingSetTarget(loadKg: 90, reps: 8, sets: 1),
                explanation: "Deload for recovery.",
                basedOnSessionCount: 1
            ),
            isSuggestionKept: true,
            monthlyFee: 140
        )

        let writer = FileTrainingPlanRepository(file: file)
        try await writer.save(snapshot)
        let trial = CoachingTrial(
            findingID: "late-bedtime-rir",
            rationale: "Sleep timing aligned with lower next-day RIR across six day pairs.",
            change: "Try the suggested wind-down before a strength session.",
            successMeasure: "Compare the observed effect after one week.",
            baselineEffect: 1.2,
            baselineSampleSize: 6,
            startedAt: Date(timeIntervalSince1970: 1_760_000_000),
            reviewDate: Date(timeIntervalSince1970: 1_760_604_800)
        )
        try await writer.saveCoachingTrial(trial)
        let reopened = FileTrainingPlanRepository(file: file)
        let loaded = try #require(await reopened.load())
        #expect(loaded.coachingTrial == trial)
        #expect(loaded.lastSessionID == snapshot.lastSessionID)
        #expect(loaded.monthlyFee == snapshot.monthlyFee)

        try await reopened.save(snapshot)
        #expect(try await reopened.load()?.coachingTrial == trial)

        try await reopened.save(nil)
        #expect(try await FileTrainingPlanRepository(file: file).load() == nil)
    }

    @Test("initial sessions are available without a write")
    func seedsInitialSessions() async throws {
        let seeded = try makeSession(day: 1_760_000_000)
        let repository = InMemoryWorkoutSessionRepository(initial: [seeded])

        let fetched = try await repository.fetch(id: seeded.id)
        #expect(fetched == seeded)
    }
}
