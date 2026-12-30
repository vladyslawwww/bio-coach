import BioCoachDomain
import BioCoachPersistence
import Foundation
import SwiftUI

@MainActor
@Observable
final class DailyRoutineStore {
    var archive: DailyRoutineArchive = .empty
    var status: String?
    private var undoBackup: DailyRoutineArchive?
    let repository: any DailyRoutineRepositoryProtocol

    var canUndo: Bool {
        undoBackup != nil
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
        let previous = archive
        do {
            archive = try await repository.saveConfig(config)
            undoBackup = previous
            status = "Routine schedule saved."
            return true
        } catch {
            status = "Could not save routine schedule."
            return false
        }
    }

    @discardableResult
    func markCompleted(itemID: String, dayID: String) async -> Bool {
        let previous = archive
        do {
            archive = try await repository.markCompleted(itemID: itemID, dayID: dayID)
            undoBackup = previous
            status = "Marked done."
            return true
        } catch {
            status = "Could not update routine item."
            return false
        }
    }

    @discardableResult
    func markSkipped(itemID: String, dayID: String) async -> Bool {
        let previous = archive
        do {
            archive = try await repository.markSkipped(itemID: itemID, dayID: dayID)
            undoBackup = previous
            status = "Skipped for today — zero shame."
            return true
        } catch {
            status = "Could not skip routine item."
            return false
        }
    }

    @discardableResult
    func clearOverride(itemID: String, dayID: String) async -> Bool {
        let previous = archive
        do {
            archive = try await repository.clearOverride(itemID: itemID, dayID: dayID)
            undoBackup = previous
            status = "Restored item to due."
            return true
        } catch {
            status = "Could not reset routine item."
            return false
        }
    }

    @discardableResult
    func undoLastChange() async -> Bool {
        guard let backup = undoBackup else { return false }
        do {
            archive = try await repository.restoreArchive(backup)
            undoBackup = nil
            status = "Undid last routine change."
            return true
        } catch {
            status = "Could not undo routine change."
            return false
        }
    }

    @discardableResult
    func restoreArchive(_ target: DailyRoutineArchive) async -> Bool {
        do {
            archive = try await repository.restoreArchive(target)
            undoBackup = nil
            status = "Restored routine archive."
            return true
        } catch {
            status = "Could not restore routine archive."
            return false
        }
    }

    @discardableResult
    func updateItem(
        id: String,
        cadenceDays: Int? = nil,
        isEnabled: Bool? = nil,
        slot: RoutineSlot? = nil
    ) async -> Bool {
        do {
            let next = try archive.config.updatingItem(
                id: id,
                cadenceDays: cadenceDays,
                isEnabled: isEnabled,
                slot: slot
            )
            return await saveConfig(next)
        } catch {
            status = "Routine cadence must be between 1 and 90 days."
            return false
        }
    }
}
