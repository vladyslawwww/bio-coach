import BioCoachDomain
import BioCoachPersistence
import Foundation
import SwiftUI

@MainActor
@Observable
final class DailyRoutineStore {
    private enum PendingUndo {
        case config(previous: DailyRoutineConfig, applied: DailyRoutineConfig)
        case itemStatus(
            itemID: String,
            dayID: String,
            previous: RoutineOverrideState,
            applied: RoutineOverrideState
        )
    }

    var archive: DailyRoutineArchive = .empty
    var status: String?
    private var pendingUndo: PendingUndo?
    let repository: any DailyRoutineRepositoryProtocol

    var canUndo: Bool {
        pendingUndo != nil
    }

    init(repository: any DailyRoutineRepositoryProtocol = DailyRoutineRepository.local) {
        self.repository = repository
    }

    func refresh() async {
        do {
            archive = try await repository.loadArchive()
        } catch {
            status = "Could not load routine settings."
        }
    }

    @discardableResult
    func saveConfig(_ config: DailyRoutineConfig) async -> Bool {
        let previous = archive.config
        do {
            archive = try await repository.saveConfig(config)
            pendingUndo = .config(previous: previous, applied: config)
            status = "Routine schedule saved."
            return true
        } catch {
            status = "Could not save routine schedule."
            return false
        }
    }

    @discardableResult
    func replaceConfig(_ config: DailyRoutineConfig, ifCurrent expected: DailyRoutineConfig) async -> Bool {
        do {
            let replaced = try await repository.replaceConfig(config, ifCurrent: expected)
            await refresh()
            return replaced
        } catch {
            return false
        }
    }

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
        case let .config(previous, applied):
            await replaceConfig(previous, ifCurrent: applied)
        case let .itemStatus(itemID, dayID, previous, applied):
            await replaceItemStatus(itemID: itemID, dayID: dayID, to: previous, ifCurrent: applied)
        }
        pendingUndo = nil
        status = restored ? "Undid last routine change." : "Could not undo routine change."
        return restored
    }

    func overrideState(itemID: String, dayID: String) -> RoutineOverrideState {
        let override = archive.override(for: dayID)
        if override.completedItemIDs.contains(itemID) {
            return .completed
        }
        if override.skippedItemIDs.contains(itemID) {
            return .skipped
        }
        return .open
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
