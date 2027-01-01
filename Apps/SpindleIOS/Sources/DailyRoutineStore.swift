import Foundation
import SpindleDomain
import SpindlePersistence
import SwiftUI

@MainActor
@Observable
final class DailyRoutineStore {
    enum PendingUndo {
        case config(DailyRoutineConfigPatch)
        case itemStatus(
            itemID: String,
            dayID: String,
            previous: RoutineOverrideState,
            applied: RoutineOverrideState
        )
    }

    var archive: DailyRoutineArchive = .empty
    var status: String?
    /// False until the saved list was read once, so the standard one is never taken for it.
    private(set) var hasLoaded = false
    var pendingUndo: PendingUndo?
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
            hasLoaded = true
        } catch {
            status = "Could not load routine settings."
        }
    }

    @discardableResult
    func saveConfig(_ config: DailyRoutineConfig) async -> Bool {
        let previous = archive.config
        do {
            archive = try await repository.saveConfig(config)
            pendingUndo = .config(DailyRoutineConfigPatch.diff(from: previous, to: config))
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
    func revertConfigPatch(_ patch: DailyRoutineConfigPatch) async -> Bool {
        do {
            let reverted = try await repository.revertConfigPatch(patch)
            await refresh()
            return reverted
        } catch {
            return false
        }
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
}
