public import BioCoachDomain
public import Foundation

/// Local-first persistence contract for the active hypertrophy mesocycle plan.
public protocol MesocycleRepositoryProtocol: Sendable {
    func save(_ plan: MesocyclePlan?) async throws
    func load() async throws -> MesocyclePlan?
}

/// Deterministic in-memory mesocycle store for tests, previews, and launch scenarios.
public actor InMemoryMesocycleRepository: MesocycleRepositoryProtocol {
    private var plan: MesocyclePlan?

    public init(initial: MesocyclePlan? = nil) {
        plan = initial
    }

    public func save(_ plan: MesocyclePlan?) async throws {
        self.plan = plan
    }

    public func load() async throws -> MesocyclePlan? {
        plan
    }
}

/// Atomically persists the active hypertrophy mesocycle on device with file protection.
public actor FileMesocycleRepository: MesocycleRepositoryProtocol {
    private let store: AtomicJSONFileStore<MesocyclePlan>

    public init(file: URL) {
        store = AtomicJSONFileStore(file: file)
    }

    public func save(_ plan: MesocyclePlan?) throws {
        try store.write(plan)
    }

    public func load() throws -> MesocyclePlan? {
        try store.read()
    }
}
