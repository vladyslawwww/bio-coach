import BioCoachDomain
import BioCoachPersistence
import Foundation

extension DailyRoutineStore {
    @discardableResult
    func markCompleted(itemID: String, dayID: String) async -> Bool {
        await updateItemStatus(
            itemID: itemID,
            dayID: dayID,
            to: .completed,
            successMessage: "Marked done.",
            failureMessage: "Could not update routine item."
        )
    }

    @discardableResult
    func markSkipped(itemID: String, dayID: String) async -> Bool {
        await updateItemStatus(
            itemID: itemID,
            dayID: dayID,
            to: .skipped,
            successMessage: "Skipped for today — zero shame.",
            failureMessage: "Could not skip routine item."
        )
    }

    @discardableResult
    func clearOverride(itemID: String, dayID: String) async -> Bool {
        await updateItemStatus(
            itemID: itemID,
            dayID: dayID,
            to: .open,
            successMessage: "Restored item to due.",
            failureMessage: "Could not reset routine item."
        )
    }

    @discardableResult
    func replaceItemStatus(
        itemID: String,
        dayID: String,
        to next: RoutineOverrideState,
        ifCurrent expected: RoutineOverrideState
    ) async -> Bool {
        do {
            let replaced = try await repository.replaceItemStatus(
                itemID: itemID,
                dayID: dayID,
                to: next,
                ifCurrent: expected
            )
            await refresh()
            return replaced
        } catch {
            return false
        }
    }

    @discardableResult
    func undoLastChange() async -> Bool {
        guard let action = pendingUndo else { return false }
        let restored: Bool = switch action {
        case let .config(patch):
            await revertConfigPatch(patch)
        case let .itemStatus(itemID, dayID, previous, applied):
            await replaceItemStatus(itemID: itemID, dayID: dayID, to: previous, ifCurrent: applied)
        }
        pendingUndo = nil
        status = restored ? "Undid last routine change." : "Could not undo routine change."
        return restored
    }

    private func updateItemStatus(
        itemID: String,
        dayID: String,
        to next: RoutineOverrideState,
        successMessage: String,
        failureMessage: String
    ) async -> Bool {
        let previous = overrideState(itemID: itemID, dayID: dayID)
        do {
            archive = switch next {
            case .completed: try await repository.markCompleted(itemID: itemID, dayID: dayID)
            case .skipped: try await repository.markSkipped(itemID: itemID, dayID: dayID)
            case .open: try await repository.clearOverride(itemID: itemID, dayID: dayID)
            }
            pendingUndo = .itemStatus(itemID: itemID, dayID: dayID, previous: previous, applied: next)
            status = successMessage
            return true
        } catch {
            status = failureMessage
            return false
        }
    }
}
