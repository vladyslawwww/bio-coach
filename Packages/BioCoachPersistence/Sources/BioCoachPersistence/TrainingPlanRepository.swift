public import BioCoachDomain
public import Foundation

/// Local-first persistence contract for the active next-session recommendation and recovery inputs.
public protocol TrainingPlanRepositoryProtocol: Sendable {
    func save(_ plan: TrainingPlanSnapshot?) async throws
    func load() async throws -> TrainingPlanSnapshot?
}

/// Deterministic in-memory training plan store for tests, previews, and scenarios.
public actor InMemoryTrainingPlanRepository: TrainingPlanRepositoryProtocol {
    private var snapshot: TrainingPlanSnapshot?

    public init(initial: TrainingPlanSnapshot? = nil) {
        snapshot = initial
    }

    public func save(_ plan: TrainingPlanSnapshot?) async throws {
        snapshot = plan
    }

    public func load() async throws -> TrainingPlanSnapshot? {
        snapshot
    }
}

/// Atomically persists the latest training plan snapshot on this device.
public actor FileTrainingPlanRepository: TrainingPlanRepositoryProtocol {
    private let store: AtomicJSONFileStore<TrainingPlanSnapshot>

    public init(file: URL) {
        store = AtomicJSONFileStore(file: file)
    }

    public func save(_ plan: TrainingPlanSnapshot?) throws {
        try store.write(plan)
    }

    public func load() throws -> TrainingPlanSnapshot? {
        try store.read()
    }
}
