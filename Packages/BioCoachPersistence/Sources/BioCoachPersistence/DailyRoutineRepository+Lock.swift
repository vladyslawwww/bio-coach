import BioCoachDomain
import Foundation

/// Scoped per-item day override state for conflict-safe mutations and undo.
public enum RoutineOverrideState: String, Codable, Equatable, Sendable {
    case completed
    case skipped
    case open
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
