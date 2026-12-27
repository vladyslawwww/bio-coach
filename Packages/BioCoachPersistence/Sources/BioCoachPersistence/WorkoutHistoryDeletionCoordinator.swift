public import Foundation

public struct WorkoutDeletionProgress: Equatable, Sendable {
    public let id: UUID
    public let localDeletionPending: Bool
    public let healthDeletionPending: Bool

    public var isPending: Bool {
        localDeletionPending || healthDeletionPending
    }
}

/// Coordinates durable tombstones with local history and an injected Apple Health deletion leg.
public actor WorkoutHistoryDeletionCoordinator {
    private let sessions: any WorkoutSessionRepositoryProtocol
    private let tombstones: any WorkoutDeletionTombstoneStoreProtocol

    public init(
        sessions: any WorkoutSessionRepositoryProtocol,
        tombstones: any WorkoutDeletionTombstoneStoreProtocol
    ) {
        self.sessions = sessions
        self.tombstones = tombstones
    }

    public func delete(
        id: UUID,
        deleteHealthWorkout: @Sendable (UUID) async throws -> Bool
    ) async throws -> WorkoutDeletionProgress {
        try await tombstones.markDeleted(id: id, localDeletionPending: true, healthDeletionPending: true)
        do {
            try await sessions.delete(id: id)
            try await tombstones.update(id: id, localDeletionPending: false, healthDeletionPending: nil)
        } catch {
            return WorkoutDeletionProgress(id: id, localDeletionPending: true, healthDeletionPending: true)
        }
        return await deleteHealthLeg(id: id, using: deleteHealthWorkout)
    }

    public func retryPending(
        deleteHealthWorkout: @Sendable (UUID) async throws -> Bool
    ) async throws -> [WorkoutDeletionProgress] {
        let pending = try await tombstones.fetchAll().filter {
            $0.localDeletionPending || $0.healthDeletionPending
        }
        var progress: [WorkoutDeletionProgress] = []
        for entry in pending {
            var localPending = entry.localDeletionPending
            var healthPending = entry.healthDeletionPending
            if localPending {
                do {
                    try await sessions.delete(id: entry.id)
                    try await tombstones.update(
                        id: entry.id,
                        localDeletionPending: false,
                        healthDeletionPending: nil
                    )
                    localPending = false
                } catch {
                    progress.append(WorkoutDeletionProgress(
                        id: entry.id,
                        localDeletionPending: true,
                        healthDeletionPending: healthPending
                    ))
                    continue
                }
            }
            if healthPending {
                let result = await deleteHealthLeg(id: entry.id, using: deleteHealthWorkout)
                healthPending = result.healthDeletionPending
            }
            progress.append(WorkoutDeletionProgress(
                id: entry.id,
                localDeletionPending: localPending,
                healthDeletionPending: healthPending
            ))
        }
        return progress
    }

    private func deleteHealthLeg(
        id: UUID,
        using deleteHealthWorkout: @Sendable (UUID) async throws -> Bool
    ) async -> WorkoutDeletionProgress {
        do {
            _ = try await deleteHealthWorkout(id)
            try await tombstones.update(id: id, localDeletionPending: nil, healthDeletionPending: false)
            return WorkoutDeletionProgress(id: id, localDeletionPending: false, healthDeletionPending: false)
        } catch {
            return WorkoutDeletionProgress(id: id, localDeletionPending: false, healthDeletionPending: true)
        }
    }
}
