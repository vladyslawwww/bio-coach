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
    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    public func save(_ plan: TrainingPlanSnapshot?) throws {
        guard let plan else {
            if FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.removeItem(at: file)
            }
            return
        }
        let data = try JSONEncoder().encode(plan)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    public func load() throws -> TrainingPlanSnapshot? {
        do {
            let data = try Data(contentsOf: file)
            return try JSONDecoder().decode(TrainingPlanSnapshot.self, from: data)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }
}
