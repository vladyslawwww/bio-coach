public import Foundation

/// Synthetic deletion adapter for regression tests and DEBUG scenarios.
public actor FakeHealthWorkoutDeletionSource: HealthWorkoutDeletionSourceProtocol {
    private var ownedWorkoutIDs: Set<UUID>
    private let unrelatedWorkoutIDs: Set<UUID>
    private var failuresRemaining: Int

    public init(
        ownedWorkoutIDs: Set<UUID> = [],
        unrelatedWorkoutIDs: Set<UUID> = [],
        failuresRemaining: Int = 0
    ) {
        self.ownedWorkoutIDs = ownedWorkoutIDs
        self.unrelatedWorkoutIDs = unrelatedWorkoutIDs
        self.failuresRemaining = max(0, failuresRemaining)
    }

    public var remainingWorkoutIDs: Set<UUID> {
        ownedWorkoutIDs.union(unrelatedWorkoutIDs)
    }

    public func deleteBioCoachWorkout(id: UUID) async throws -> Bool {
        if failuresRemaining > 0 {
            failuresRemaining -= 1
            throw HealthSyncError.queryFailed("synthetic delete failure")
        }
        guard ownedWorkoutIDs.contains(id) else { return false }
        ownedWorkoutIDs.remove(id)
        return true
    }
}
