import BioCoachDomain
import BioCoachPersistence
import Foundation

extension WellnessRoutineStore {
    @discardableResult
    func deleteWaterLog(_ log: WaterIntakeLog) async -> Bool {
        do {
            try await repository.deleteWaterLog(id: log.id)
            deletedWaterLog = log
            deletedSupplementLog = nil
            canUndoDeletion = true
            await refresh()
            status = "Water log deleted."
            return true
        } catch {
            status = "Could not delete this water log."
            return false
        }
    }

    @discardableResult
    func deleteSupplementLog(_ log: SupplementIntakeLog) async -> Bool {
        do {
            try await repository.deleteSupplementLog(id: log.id)
            deletedWaterLog = nil
            deletedSupplementLog = log
            canUndoDeletion = true
            await refresh()
            status = "Supplement log deleted."
            return true
        } catch {
            status = "Could not delete this supplement log."
            return false
        }
    }

    func undoDeletion() async {
        do {
            if let deletedWaterLog {
                try await repository.restoreWaterLog(deletedWaterLog)
            } else if let deletedSupplementLog {
                try await repository.restoreSupplementLog(deletedSupplementLog)
            } else {
                return
            }
            deletedWaterLog = nil
            deletedSupplementLog = nil
            canUndoDeletion = false
            await refresh()
            status = "Deleted log restored."
        } catch {
            status = "Could not restore the deleted log."
        }
    }
}
