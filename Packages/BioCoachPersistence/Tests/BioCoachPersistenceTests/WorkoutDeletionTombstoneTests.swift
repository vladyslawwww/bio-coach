import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

private actor SyntheticHealthWorkoutDeletion {
    private var failuresRemaining: Int
    private var storedIDs: Set<UUID>

    init(ids: Set<UUID>, failuresRemaining: Int) {
        storedIDs = ids
        self.failuresRemaining = failuresRemaining
    }

    func delete(_ id: UUID) throws -> Bool {
        if failuresRemaining > 0 {
            failuresRemaining -= 1
            throw SyntheticDeletionError.failed
        }
        return storedIDs.remove(id) != nil
    }

    var remainingIDs: Set<UUID> {
        storedIDs
    }
}

private enum SyntheticDeletionError: Error {
    case failed
}

@Suite("Workout deletion tombstones")
struct WorkoutDeletionTombstoneTests {
    @Test("AC-1: tombstone and pending HealthKit leg survive repository reopen")
    func tombstoneSurvivesRelaunch() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer {
            if FileManager.default.fileExists(atPath: directory.path) {
                do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
            }
        }
        let id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000053"))
        let file = directory.appending(path: "deleted-workouts.json")
        let writer = FileWorkoutDeletionTombstoneRepository(file: file)
        try await writer.markDeleted(id: id, localDeletionPending: false, healthDeletionPending: true)

        let reopened = FileWorkoutDeletionTombstoneRepository(file: file)
        #expect(try await reopened.fetchAll() == [WorkoutDeletionTombstone(
            id: id,
            localDeletionPending: false,
            healthDeletionPending: true
        )])
        try await reopened.update(id: id, localDeletionPending: nil, healthDeletionPending: false)
        #expect(try await FileWorkoutDeletionTombstoneRepository(file: file).fetchAll() == [
            WorkoutDeletionTombstone(id: id, localDeletionPending: false, healthDeletionPending: false),
        ])
    }

    @Test("AC-1: failed HealthKit deletion stays pending and retry after relaunch finishes both legs")
    func pendingHealthDeletionRetriesAfterRelaunch() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer {
            if FileManager.default.fileExists(atPath: directory.path) {
                do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
            }
        }
        let id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000055"))
        let sessionFile = directory.appending(path: "workouts.json")
        let tombstoneFile = directory.appending(path: "deleted-workouts.json")
        let session = WorkoutSession(
            id: id,
            startedAt: Date(timeIntervalSince1970: 1_760_000_000),
            durationMinutes: 30,
            sets: []
        )
        let health = SyntheticHealthWorkoutDeletion(ids: [id], failuresRemaining: 1)
        let initialRepository = FileWorkoutSessionRepository(file: sessionFile)
        try await initialRepository.upsert(session)
        let initialCoordinator = WorkoutHistoryDeletionCoordinator(
            sessions: initialRepository,
            tombstones: FileWorkoutDeletionTombstoneRepository(file: tombstoneFile)
        )

        let firstProgress = try await initialCoordinator.delete(id: id) { workoutID in
            try await health.delete(workoutID)
        }

        #expect(firstProgress.id == id)
        #expect(firstProgress.localDeletionPending == false)
        #expect(firstProgress.healthDeletionPending)
        #expect(try await FileWorkoutSessionRepository(file: sessionFile).fetch(id: id) == nil)
        #expect(await health.remainingIDs == [id])

        let reopenedCoordinator = WorkoutHistoryDeletionCoordinator(
            sessions: FileWorkoutSessionRepository(file: sessionFile),
            tombstones: FileWorkoutDeletionTombstoneRepository(file: tombstoneFile)
        )
        let retries = try await reopenedCoordinator.retryPending { workoutID in
            try await health.delete(workoutID)
        }

        #expect(retries.map(\.id) == [id])
        #expect(retries.first?.localDeletionPending == false)
        #expect(retries.first?.healthDeletionPending == false)
        #expect(await health.remainingIDs.isEmpty)
        #expect(try await FileWorkoutDeletionTombstoneRepository(file: tombstoneFile).fetchAll()
            .map(\.id) == [id])
    }
}
