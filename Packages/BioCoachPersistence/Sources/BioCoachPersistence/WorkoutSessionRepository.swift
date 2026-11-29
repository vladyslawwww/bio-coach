public import BioCoachDomain
public import Foundation

/// Local-first persistence contract for completed strength sessions.
public protocol WorkoutSessionRepositoryProtocol: Sendable {
    func upsert(_ session: WorkoutSession) async throws
    func fetch(id: UUID) async throws -> WorkoutSession?
    func fetchAll() async throws -> [WorkoutSession]
    func delete(id: UUID) async throws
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
}
