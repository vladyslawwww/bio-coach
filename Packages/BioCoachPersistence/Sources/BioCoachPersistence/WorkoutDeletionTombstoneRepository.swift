public import Foundation

/// Durable suppression record preventing a deleted HealthKit workout from returning on the next sync.
public struct WorkoutDeletionTombstone: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public var localDeletionPending: Bool
    public var healthDeletionPending: Bool

    public init(id: UUID, localDeletionPending: Bool, healthDeletionPending: Bool) {
        self.id = id
        self.localDeletionPending = localDeletionPending
        self.healthDeletionPending = healthDeletionPending
    }
}

public protocol WorkoutDeletionTombstoneStoreProtocol: Sendable {
    func markDeleted(id: UUID, localDeletionPending: Bool, healthDeletionPending: Bool) async throws
    func update(id: UUID, localDeletionPending: Bool?, healthDeletionPending: Bool?) async throws
    func fetchAll() async throws -> [WorkoutDeletionTombstone]
}

public actor InMemoryWorkoutDeletionTombstoneStore: WorkoutDeletionTombstoneStoreProtocol {
    private var tombstones: [UUID: WorkoutDeletionTombstone] = [:]

    public init() {}

    public func markDeleted(id: UUID, localDeletionPending: Bool, healthDeletionPending: Bool) {
        tombstones[id] = WorkoutDeletionTombstone(
            id: id,
            localDeletionPending: localDeletionPending,
            healthDeletionPending: healthDeletionPending
        )
    }

    public func update(id: UUID, localDeletionPending: Bool? = nil, healthDeletionPending: Bool? = nil) {
        guard var tombstone = tombstones[id] else { return }
        if let localDeletionPending {
            tombstone.localDeletionPending = localDeletionPending
        }
        if let healthDeletionPending {
            tombstone.healthDeletionPending = healthDeletionPending
        }
        tombstones[id] = tombstone
    }

    public func fetchAll() -> [WorkoutDeletionTombstone] {
        tombstones.values.sorted { $0.id.uuidString < $1.id.uuidString }
    }
}

public actor FileWorkoutDeletionTombstoneRepository: WorkoutDeletionTombstoneStoreProtocol {
    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    public func markDeleted(id: UUID, localDeletionPending: Bool, healthDeletionPending: Bool) throws {
        var entries = try read()
        entries[id] = WorkoutDeletionTombstone(
            id: id,
            localDeletionPending: localDeletionPending,
            healthDeletionPending: healthDeletionPending
        )
        try write(entries)
    }

    public func update(
        id: UUID,
        localDeletionPending: Bool? = nil,
        healthDeletionPending: Bool? = nil
    ) throws {
        var entries = try read()
        guard var entry = entries[id] else { return }
        if let localDeletionPending {
            entry.localDeletionPending = localDeletionPending
        }
        if let healthDeletionPending {
            entry.healthDeletionPending = healthDeletionPending
        }
        entries[id] = entry
        try write(entries)
    }

    public func fetchAll() throws -> [WorkoutDeletionTombstone] {
        try Array(read().values).sorted { $0.id.uuidString < $1.id.uuidString }
    }

    private func read() throws -> [UUID: WorkoutDeletionTombstone] {
        do {
            let records = try JSONDecoder().decode(
                [WorkoutDeletionTombstone].self,
                from: Data(contentsOf: file)
            )
            return Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })
        } catch CocoaError.fileReadNoSuchFile {
            return [:]
        }
    }

    private func write(_ entries: [UUID: WorkoutDeletionTombstone]) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(Array(entries.values))
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
