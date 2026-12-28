import BioCoachDomain
import BioCoachSync
import Foundation
import Testing

@Suite("HealthKit workout deletion")
struct WorkoutDeletionTests {
    @Test("AC-1: removes only the exact Bio-Coach-owned workout and preserves unrelated records")
    func removesOwnedWorkoutOnly() async throws {
        let ownedID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000050"))
        let unrelatedID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000051"))
        let source = FakeHealthWorkoutDeletionSource(
            ownedWorkoutIDs: [ownedID],
            unrelatedWorkoutIDs: [unrelatedID]
        )

        let deleted = try await source.deleteBioCoachWorkout(id: ownedID)

        #expect(deleted)
        #expect(await source.remainingWorkoutIDs == [unrelatedID])
        #expect(try await source.deleteBioCoachWorkout(id: unrelatedID) == false)
        #expect(await source.remainingWorkoutIDs == [unrelatedID])
    }

    @Test("AC-1: failed deletion reports a pending retry and succeeds on retry")
    func failedDeletionCanRetry() async throws {
        let id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000052"))
        let source = FakeHealthWorkoutDeletionSource(ownedWorkoutIDs: [id], failuresRemaining: 1)

        await #expect(throws: HealthSyncError.queryFailed("synthetic delete failure")) {
            try await source.deleteBioCoachWorkout(id: id)
        }
        #expect(await source.remainingWorkoutIDs == [id])
        #expect(try await source.deleteBioCoachWorkout(id: id))
        #expect(await source.remainingWorkoutIDs.isEmpty)
    }

    @Test("AC-1: tombstones keep a deleted HealthKit copy out of merged history")
    func mergerExcludesDeletedWorkout() throws {
        let id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000054"))
        let unrelatedID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000056"))
        let workout = WorkoutSession(
            id: id,
            startedAt: Date(timeIntervalSince1970: 1_760_000_000),
            durationMinutes: 40,
            sets: [],
            source: .appleHealth
        )
        let snapshot = DailyHealthSnapshot(
            id: "2025-10-16",
            day: Date(timeIntervalSince1970: 1_760_000_000),
            steps: 0,
            activeEnergyKcal: 0,
            workouts: [workout, WorkoutSession(
                id: unrelatedID,
                startedAt: Date(timeIntervalSince1970: 1_760_000_100),
                durationMinutes: 35,
                sets: [],
                source: .appleHealth
            )]
        )

        let merged = HealthSnapshotMerger().merge([snapshot], excludingWorkoutIDs: [id])

        #expect(merged.first?.workouts.map(\.id) == [unrelatedID])
    }
}
