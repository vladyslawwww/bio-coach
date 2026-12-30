public import BioCoachDomain
public import Foundation

/// Local-first persistence contract for configurable daily routines and per-day check-offs/skips.
public protocol DailyRoutineRepositoryProtocol: Sendable {
    func loadArchive() async throws -> DailyRoutineArchive
    @discardableResult
    func saveConfig(_ config: DailyRoutineConfig) async throws -> DailyRoutineArchive
    @discardableResult
    func markCompleted(itemID: String, dayID: String) async throws -> DailyRoutineArchive
    @discardableResult
    func markSkipped(itemID: String, dayID: String) async throws -> DailyRoutineArchive
    @discardableResult
    func clearOverride(itemID: String, dayID: String) async throws -> DailyRoutineArchive
    @discardableResult
    func deleteDayOverride(dayID: String) async throws -> DailyRoutineArchive
    @discardableResult
    func restoreArchive(_ archive: DailyRoutineArchive) async throws -> DailyRoutineArchive
}

/// Actor-backed local archive for `DailyRoutineArchive`. Pass `file: nil` for in-memory tests.
public actor DailyRoutineRepository: DailyRoutineRepositoryProtocol {
    private let store: AtomicJSONFileStore<DailyRoutineArchive>?
    private var memory = DailyRoutineArchive.empty

    public init(file: URL? = nil) {
        store = file.map { AtomicJSONFileStore(file: $0) }
    }

    public static var local: DailyRoutineRepository {
        DailyRoutineRepository(
            file: URL.applicationSupportDirectory.appending(path: "BioCoach/daily-routine.json")
        )
    }

    public func loadArchive() throws -> DailyRoutineArchive {
        try store?.read() ?? memory
    }

    @discardableResult
    public func saveConfig(_ config: DailyRoutineConfig) throws -> DailyRoutineArchive {
        let current = try loadArchive()
        let updated = DailyRoutineArchive(config: config, dayOverrides: current.dayOverrides)
        try persist(updated)
        return updated
    }

    @discardableResult
    public func markCompleted(itemID: String, dayID: String) throws -> DailyRoutineArchive {
        try mutateOverride(dayID: dayID) { existing in
            var completed = Set(existing.completedItemIDs)
            var skipped = Set(existing.skippedItemIDs)
            completed.insert(itemID)
            skipped.remove(itemID)
            return RoutineDayOverride(
                dayID: dayID,
                completedItemIDs: Array(completed),
                skippedItemIDs: Array(skipped)
            )
        }
    }

    @discardableResult
    public func markSkipped(itemID: String, dayID: String) throws -> DailyRoutineArchive {
        try mutateOverride(dayID: dayID) { existing in
            var completed = Set(existing.completedItemIDs)
            var skipped = Set(existing.skippedItemIDs)
            completed.remove(itemID)
            skipped.insert(itemID)
            return RoutineDayOverride(
                dayID: dayID,
                completedItemIDs: Array(completed),
                skippedItemIDs: Array(skipped)
            )
        }
    }

    @discardableResult
    public func clearOverride(itemID: String, dayID: String) throws -> DailyRoutineArchive {
        try mutateOverride(dayID: dayID) { existing in
            let completed = existing.completedItemIDs.filter { $0 != itemID }
            let skipped = existing.skippedItemIDs.filter { $0 != itemID }
            return RoutineDayOverride(
                dayID: dayID,
                completedItemIDs: completed,
                skippedItemIDs: skipped
            )
        }
    }

    @discardableResult
    public func deleteDayOverride(dayID: String) throws -> DailyRoutineArchive {
        let current = try loadArchive()
        var overrides = current.dayOverrides
        overrides.removeValue(forKey: dayID)
        let updated = DailyRoutineArchive(config: current.config, dayOverrides: overrides)
        try persist(updated)
        return updated
    }

    @discardableResult
    public func restoreArchive(_ archive: DailyRoutineArchive) throws -> DailyRoutineArchive {
        try persist(archive)
        return archive
    }

    private func mutateOverride(
        dayID: String,
        transform: (RoutineDayOverride) -> RoutineDayOverride
    ) throws -> DailyRoutineArchive {
        let current = try loadArchive()
        let nextOverride = transform(current.override(for: dayID))
        var overrides = current.dayOverrides
        if nextOverride.isEmpty {
            overrides.removeValue(forKey: dayID)
        } else {
            overrides[dayID] = nextOverride
        }
        let updated = DailyRoutineArchive(config: current.config, dayOverrides: overrides)
        try persist(updated)
        return updated
    }

    private func persist(_ archive: DailyRoutineArchive) throws {
        if let store {
            try store.write(archive)
        } else {
            memory = archive
        }
    }
}
