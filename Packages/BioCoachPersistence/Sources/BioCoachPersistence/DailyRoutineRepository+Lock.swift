import BioCoachDomain
import Foundation

/// Scoped per-item day override state for conflict-safe mutations and undo.
public enum RoutineOverrideState: String, Codable, Equatable, Sendable {
    case completed
    case skipped
    case open
}

/// Process-wide per-file lock serializing read-modify-write transactions across actor instances.
final class DailyRoutineFileLockRegistry:
    // SAFETY: Mutable lock dictionary is synchronized by registryLock.
    @unchecked Sendable
{
    static let shared = DailyRoutineFileLockRegistry()
    private let registryLock = NSLock()
    private var locks: [String: NSRecursiveLock] = [:]

    func lock(for file: URL) -> NSRecursiveLock {
        let key = file.standardizedFileURL.resolvingSymlinksInPath().path
        registryLock.lock()
        defer { registryLock.unlock() }
        if let existing = locks[key] {
            return existing
        }
        let created = NSRecursiveLock()
        locks[key] = created
        return created
    }
}

extension DailyRoutineRepository {
    static func currentState(
        itemID: String,
        in override: RoutineDayOverride
    ) -> RoutineOverrideState {
        if override.completedItemIDs.contains(itemID) {
            return .completed
        }
        if override.skippedItemIDs.contains(itemID) {
            return .skipped
        }
        return .open
    }

    static func applyState(
        _ state: RoutineOverrideState,
        itemID: String,
        to existing: RoutineDayOverride
    ) -> RoutineDayOverride {
        var completed = Set(existing.completedItemIDs)
        var skipped = Set(existing.skippedItemIDs)
        completed.remove(itemID)
        skipped.remove(itemID)
        if state == .completed {
            completed.insert(itemID)
        }
        if state == .skipped {
            skipped.insert(itemID)
        }
        return RoutineDayOverride(
            dayID: existing.dayID,
            completedItemIDs: Array(completed),
            skippedItemIDs: Array(skipped)
        )
    }
}
