public import BioCoachDomain
public import Foundation

/// Local-first persistence contract for durable user training style preferences.
public protocol TrainingStyleRepositoryProtocol: Sendable {
    func load() async throws -> TrainingStylePreferences?
    func save(_ preferences: TrainingStylePreferences) async throws
}

/// Deterministic in-memory store for training style preferences.
public actor InMemoryTrainingStyleRepository: TrainingStyleRepositoryProtocol {
    private var current: TrainingStylePreferences?

    public init(initial: TrainingStylePreferences? = nil) {
        current = initial
    }

    public func load() async throws -> TrainingStylePreferences? {
        current
    }

    public func save(_ preferences: TrainingStylePreferences) async throws {
        current = preferences
    }
}

/// Atomically persists user training style defaults on device.
public actor FileTrainingStyleRepository: TrainingStyleRepositoryProtocol {
    private let store: AtomicJSONFileStore<TrainingStylePreferences>

    public init(file: URL) {
        store = AtomicJSONFileStore(file: file)
    }

    public static var local: FileTrainingStyleRepository {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL.temporaryDirectory
        let file = base
            .appendingPathComponent("BioCoach", isDirectory: true)
            .appendingPathComponent("training-style-preferences.json")
        return FileTrainingStyleRepository(file: file)
    }

    public func load() throws -> TrainingStylePreferences? {
        try store.read()
    }

    public func save(_ preferences: TrainingStylePreferences) throws {
        try store.write(preferences)
    }
}
