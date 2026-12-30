public import BioCoachDomain
public import Foundation

/// Local-first persistence contract for configurable daily routines and per-day check-offs/skips.
public protocol DailyRoutineRepositoryProtocol: Sendable {
    func loadArchive() async throws -> DailyRoutineArchive
    @discardableResult
    func saveConfig(_ config: DailyRoutineConfig) async throws -> DailyRoutineArchive
    @discardableResult
    func replaceConfig(
        _ config: DailyRoutineConfig,
        ifCurrent expected: DailyRoutineConfig
    ) async throws -> Bool
    @discardableResult
    func revertConfigPatch(_ patch: DailyRoutineConfigPatch) async throws -> Bool
    @discardableResult
    func markCompleted(itemID: String, dayID: String) async throws -> DailyRoutineArchive
    @discardableResult
    func markSkipped(itemID: String, dayID: String) async throws -> DailyRoutineArchive
    @discardableResult
    func clearOverride(itemID: String, dayID: String) async throws -> DailyRoutineArchive
    @discardableResult
    func replaceItemStatus(
        itemID: String,
        dayID: String,
        to next: RoutineOverrideState,
        ifCurrent expected: RoutineOverrideState
    ) async throws -> Bool
    @discardableResult
    func deleteDayOverride(dayID: String) async throws -> DailyRoutineArchive
    @discardableResult
    func restoreArchive(_ archive: DailyRoutineArchive) async throws -> DailyRoutineArchive
}

/// Actor-backed local archive for `DailyRoutineArchive`. Pass `file: nil` for in-memory tests.
public actor DailyRoutineRepository: DailyRoutineRepositoryProtocol {
    private let store: AtomicJSONFileStore<DailyRoutineArchive>?
    private let file: URL?
    private var memory = DailyRoutineArchive.empty

    public init(file: URL? = nil) {
        self.file = file
        store = file.map { AtomicJSONFileStore(file: $0) }
    }

    public static var local: DailyRoutineRepository {
        DailyRoutineRepository(
            file: URL.applicationSupportDirectory.appending(path: "BioCoach/daily-routine.json")
        )
    }

    public func loadArchive() throws -> DailyRoutineArchive {
        try withFileLock { try readUnlocked() }
    }

    @discardableResult
    public func saveConfig(_ config: DailyRoutineConfig) throws -> DailyRoutineArchive {
        try withFileLock {
            let current = try readUnlocked()
            let updated = DailyRoutineArchive(config: config, dayOverrides: current.dayOverrides)
            try persistUnlocked(updated)
            return updated
        }
    }

    @discardableResult
    public func replaceConfig(
        _ config: DailyRoutineConfig,
        ifCurrent expected: DailyRoutineConfig
    ) throws -> Bool {
        try withFileLock {
            let current = try readUnlocked()
            guard current.config == expected else { return false }
            try persistUnlocked(DailyRoutineArchive(config: config, dayOverrides: current.dayOverrides))
            return true
        }
    }

    @discardableResult
    public func revertConfigPatch(_ patch: DailyRoutineConfigPatch) throws -> Bool {
        try withFileLock {
            let current = try readUnlocked()
            guard let reverted = patch.reverting(from: current.config) else { return false }
            try persistUnlocked(DailyRoutineArchive(config: reverted, dayOverrides: current.dayOverrides))
            return true
        }
    }

    @discardableResult
    public func markCompleted(itemID: String, dayID: String) throws -> DailyRoutineArchive {
        try mutateOverride(dayID: dayID) { Self.applyState(.completed, itemID: itemID, to: $0) }
    }

    @discardableResult
    public func markSkipped(itemID: String, dayID: String) throws -> DailyRoutineArchive {
        try mutateOverride(dayID: dayID) { Self.applyState(.skipped, itemID: itemID, to: $0) }
    }

    @discardableResult
    public func clearOverride(itemID: String, dayID: String) throws -> DailyRoutineArchive {
        try mutateOverride(dayID: dayID) { Self.applyState(.open, itemID: itemID, to: $0) }
    }

    @discardableResult
    public func replaceItemStatus(
        itemID: String,
        dayID: String,
        to next: RoutineOverrideState,
        ifCurrent expected: RoutineOverrideState
    ) throws -> Bool {
        try withFileLock {
            let current = try readUnlocked()
            let existing = current.override(for: dayID)
            guard Self.currentState(itemID: itemID, in: existing) == expected else { return false }
            let nextOverride = Self.applyState(next, itemID: itemID, to: existing)
            var overrides = current.dayOverrides
            overrides[dayID] = nextOverride.isEmpty ? nil : nextOverride
            try persistUnlocked(DailyRoutineArchive(config: current.config, dayOverrides: overrides))
            return true
        }
    }

    @discardableResult
    public func deleteDayOverride(dayID: String) throws -> DailyRoutineArchive {
        try withFileLock {
            let current = try readUnlocked()
            var overrides = current.dayOverrides
            overrides.removeValue(forKey: dayID)
            let updated = DailyRoutineArchive(config: current.config, dayOverrides: overrides)
            try persistUnlocked(updated)
            return updated
        }
    }

    @discardableResult
    public func restoreArchive(_ archive: DailyRoutineArchive) throws -> DailyRoutineArchive {
        try withFileLock {
            try persistUnlocked(archive)
            return archive
        }
    }

    private func withFileLock<T>(_ body: () throws -> T) throws -> T {
        guard let file else { return try body() }
        let fileLock = CanonicalFileLockRegistry.shared.lock(for: file)
        fileLock.lock()
        defer { fileLock.unlock() }
        return try body()
    }

    private func readUnlocked() throws -> DailyRoutineArchive {
        try store?.read() ?? memory
    }

    private func persistUnlocked(_ archive: DailyRoutineArchive) throws {
        if let store {
            try store.write(archive)
        } else {
            memory = archive
        }
    }

    private func mutateOverride(
        dayID: String,
        transform: (RoutineDayOverride) -> RoutineDayOverride
    ) throws -> DailyRoutineArchive {
        try withFileLock {
            let current = try readUnlocked()
            let nextOverride = transform(current.override(for: dayID))
            var overrides = current.dayOverrides
            overrides[dayID] = nextOverride.isEmpty ? nil : nextOverride
            let updated = DailyRoutineArchive(config: current.config, dayOverrides: overrides)
            try persistUnlocked(updated)
            return updated
        }
    }
}
