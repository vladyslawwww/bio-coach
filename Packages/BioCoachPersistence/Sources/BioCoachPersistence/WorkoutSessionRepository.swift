public import BioCoachDomain
public import Foundation

/// Local-first persistence contract for completed strength sessions.
public protocol WorkoutSessionRepositoryProtocol: Sendable {
    func upsert(_ session: WorkoutSession) async throws
    func fetch(id: UUID) async throws -> WorkoutSession?
    func fetchAll() async throws -> [WorkoutSession]
    func delete(id: UUID) async throws
    func applyBatch(upserts: [WorkoutSession], deleteIDs: [UUID]) async throws
}

public extension WorkoutSessionRepositoryProtocol {
    /// Default transactional fallback for single-item repositories: snapshots originals, applies
    /// upserts before deletes, and rolls back applied writes if any step fails.
    func applyBatch(upserts: [WorkoutSession], deleteIDs: [UUID]) async throws {
        var originals: [UUID: WorkoutSession] = [:]
        for id in Set(upserts.map(\.id)).union(deleteIDs) {
            originals[id] = try await fetch(id: id)
        }
        var mutatedIDs: [UUID] = []
        do {
            for session in upserts {
                try await upsert(session)
                mutatedIDs.append(session.id)
            }
            for id in deleteIDs {
                try await delete(id: id)
                mutatedIDs.append(id)
            }
        } catch {
            await rollbackBatch(ids: mutatedIDs.reversed(), originals: originals)
            throw error
        }
    }

    private func rollbackBatch(ids: ReversedCollection<[UUID]>, originals: [UUID: WorkoutSession]) async {
        for id in ids {
            do {
                if let original = originals[id] {
                    try await upsert(original)
                } else {
                    try await delete(id: id)
                }
            } catch {}
        }
    }
}

/// Deterministic in-memory session store for tests, previews, and offline capture.
public actor InMemoryWorkoutSessionRepository: WorkoutSessionRepositoryProtocol {
    private var storage: [UUID: WorkoutSession] = [:]

    public init(initial: [WorkoutSession] = []) {
        for session in initial {
            storage[session.id] = session
        }
    }

    public func upsert(_ session: WorkoutSession) async throws {
        storage[session.id] = session
    }

    public func fetch(id: UUID) async throws -> WorkoutSession? {
        storage[id]
    }

    public func fetchAll() async throws -> [WorkoutSession] {
        storage.values.sorted(by: WorkoutSession.chronologicalOrder)
    }

    public func delete(id: UUID) async throws {
        storage.removeValue(forKey: id)
    }

    public func applyBatch(upserts: [WorkoutSession], deleteIDs: [UUID]) async throws {
        for session in upserts {
            storage[session.id] = session
        }
        for id in deleteIDs {
            storage.removeValue(forKey: id)
        }
    }
}
