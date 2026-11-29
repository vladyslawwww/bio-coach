public import BioCoachDomain
public import Foundation

/// Typed errors for local planned activity block persistence.
public enum PlannedActivityRepositoryError: Error, LocalizedError, Equatable, Sendable {
    case overlappingBlock(existingId: UUID)
    case blockNotFound(UUID)
    case storageReadFailed(String)
    case storageWriteFailed(String)

    public var errorDescription: String? {
        switch self {
        case .overlappingBlock:
            "That time overlaps an already saved activity block."
        case .blockNotFound:
            "The planned activity block could not be found."
        case let .storageReadFailed(message):
            "Could not load saved plans: \(message)"
        case let .storageWriteFailed(message):
            "Could not save plan locally: \(message)"
        }
    }
}

/// Local-first persistence contract for planned gym, walk, and MVS activity blocks.
public protocol PlannedActivityRepositoryProtocol: Sendable {
    /// Saves a new planned block, throwing `.overlappingBlock` if it overlaps any saved block.
    func save(_ block: PlannedActivityBlock) async throws

    /// Updates an existing planned block, rejecting overlaps with other saved blocks.
    func update(_ block: PlannedActivityBlock) async throws

    /// Returns all persisted planned blocks ordered chronologically.
    func fetchAll() async throws -> [PlannedActivityBlock]

    /// Returns persisted planned blocks intersecting `[startDate, endDate)` ordered chronologically.
    func fetch(from startDate: Date, to endDate: Date) async throws -> [PlannedActivityBlock]

    /// Deletes a persisted block and returns it so callers can offer reversible undo/restore.
    @discardableResult
    func delete(id: UUID) async throws -> PlannedActivityBlock

    /// Restores a previously deleted block after re-validating that it does not overlap active blocks.
    func restore(_ block: PlannedActivityBlock) async throws
}

/// Shared pure collection mutations ensuring identical overlap and reverse-state rules across stores.
enum PlannedActivityStoreMutation {
    static func inserting(
        _ block: PlannedActivityBlock,
        into current: [UUID: PlannedActivityBlock]
    ) throws -> [UUID: PlannedActivityBlock] {
        if let conflict = current.values.first(where: { $0.id == block.id || $0.overlaps(block) }) {
            throw PlannedActivityRepositoryError.overlappingBlock(existingId: conflict.id)
        }
        var next = current
        next[block.id] = block
        return next
    }

    static func updating(
        _ block: PlannedActivityBlock,
        in current: [UUID: PlannedActivityBlock]
    ) throws -> [UUID: PlannedActivityBlock] {
        guard current[block.id] != nil else {
            throw PlannedActivityRepositoryError.blockNotFound(block.id)
        }
        if let conflict = current.values.first(where: { $0.id != block.id && $0.overlaps(block) }) {
            throw PlannedActivityRepositoryError.overlappingBlock(existingId: conflict.id)
        }
        var next = current
        next[block.id] = block
        return next
    }

    static func deleting(
        id: UUID,
        from current: [UUID: PlannedActivityBlock]
    ) throws -> (removed: PlannedActivityBlock, next: [UUID: PlannedActivityBlock]) {
        guard let existing = current[id] else {
            throw PlannedActivityRepositoryError.blockNotFound(id)
        }
        var next = current
        next.removeValue(forKey: id)
        return (existing, next)
    }

    static func validatedStorage(
        from blocks: [PlannedActivityBlock]
    ) throws -> [UUID: PlannedActivityBlock] {
        var indexed: [UUID: PlannedActivityBlock] = [:]
        for block in blocks {
            if indexed[block.id] != nil {
                throw PlannedActivityRepositoryError.storageReadFailed(
                    "Duplicate planned activity block ID: \(block.id.uuidString)"
                )
            }
            if let conflict = indexed.values.first(where: { $0.overlaps(block) }) {
                let msg = "Overlapping planned activity blocks: "
                    + "\(block.id.uuidString) and \(conflict.id.uuidString)"
                throw PlannedActivityRepositoryError.storageReadFailed(msg)
            }
            indexed[block.id] = block
        }
        return indexed
    }

    static func sortedBlocks(_ storage: [UUID: PlannedActivityBlock]) -> [PlannedActivityBlock] {
        storage.values.sorted { lhs, rhs in
            if lhs.startDate != rhs.startDate {
                return lhs.startDate < rhs.startDate
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    static func filterRange(
        _ blocks: [PlannedActivityBlock],
        from startDate: Date,
        to endDate: Date
    ) -> [PlannedActivityBlock] {
        guard endDate > startDate else {
            return []
        }
        return blocks.filter { $0.endDate > startDate && $0.startDate < endDate }
    }
}

/// Deterministic in-memory repository for fast unit tests, previews, and DEBUG launch scenarios.
public actor InMemoryPlannedActivityRepository: PlannedActivityRepositoryProtocol {
    private var storage: [UUID: PlannedActivityBlock] = [:]
    private var readFailureMessage: String?
    private var writeFailureMessage: String?

    public init(initial: [PlannedActivityBlock] = []) {
        for block in initial {
            storage[block.id] = block
        }
    }

    public func setReadFailure(_ message: String?) {
        readFailureMessage = message
    }

    public func setWriteFailure(_ message: String?) {
        writeFailureMessage = message
    }

    public func save(_ block: PlannedActivityBlock) async throws {
        if let writeFailureMessage {
            throw PlannedActivityRepositoryError.storageWriteFailed(writeFailureMessage)
        }
        storage = try PlannedActivityStoreMutation.inserting(block, into: storage)
    }

    public func update(_ block: PlannedActivityBlock) async throws {
        if let writeFailureMessage {
            throw PlannedActivityRepositoryError.storageWriteFailed(writeFailureMessage)
        }
        storage = try PlannedActivityStoreMutation.updating(block, in: storage)
    }

    public func fetchAll() async throws -> [PlannedActivityBlock] {
        if let readFailureMessage {
            throw PlannedActivityRepositoryError.storageReadFailed(readFailureMessage)
        }
        return PlannedActivityStoreMutation.sortedBlocks(storage)
    }

    public func fetch(from startDate: Date, to endDate: Date) async throws -> [PlannedActivityBlock] {
        let all = try await fetchAll()
        return PlannedActivityStoreMutation.filterRange(all, from: startDate, to: endDate)
    }

    @discardableResult
    public func delete(id: UUID) async throws -> PlannedActivityBlock {
        if let writeFailureMessage {
            throw PlannedActivityRepositoryError.storageWriteFailed(writeFailureMessage)
        }
        let result = try PlannedActivityStoreMutation.deleting(id: id, from: storage)
        storage = result.next
        return result.removed
    }

    public func restore(_ block: PlannedActivityBlock) async throws {
        try await save(block)
    }
}
