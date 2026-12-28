import BioCoachDomain
import BioCoachPersistence
import Foundation

extension BioCoachAppToolExecutor {
    func undoWellnessOrExercisePayload(kind: String, value: String) async -> Bool? {
        switch kind {
        case "restore_water_routine": await undoRestoreWaterRoutine(base64: value)
        case "restore_caffeine_policy": await undoRestoreCaffeinePolicy(base64: value)
        case "restore_stack_item": await undoRestoreStackItem(base64: value)
        case "delete_supplement_logs": await undoDeleteSupplementLogs(base64: value)
        case "restore_deleted_exercise": await undoRestoreDeletedExercise(base64: value)
        default: nil
        }
    }

    private func undoRestoreWaterRoutine(base64: String) async -> Bool {
        guard let snap: WaterRoutineUndoSnapshot = decodeUndoPayload(base64: base64) else { return false }
        do {
            try await wellness.repository.saveWaterRoutine(snap.routine)
            await wellness.refresh()
            return true
        } catch { return false }
    }

    private func undoRestoreCaffeinePolicy(base64: String) async -> Bool {
        guard let policy: CaffeinePolicy = decodeUndoPayload(base64: base64) else { return false }
        return await wellness.saveCaffeinePolicy(policy)
    }

    private func undoRestoreStackItem(base64: String) async -> Bool {
        guard let item: SupplementSchedule = decodeUndoPayload(base64: base64) else { return false }
        return await wellness.saveSupplementStackItem(item)
    }

    private func undoDeleteSupplementLogs(base64: String) async -> Bool {
        guard let ids: [UUID] = decodeUndoPayload(base64: base64) else { return false }
        var allRemoved = true
        for id in ids {
            if let log = wellness.snapshot.supplementLogs.first(where: { $0.id == id }) {
                let ok = await wellness.deleteSupplementLog(log)
                if !ok {
                    allRemoved = false
                }
            }
        }
        return allRemoved
    }

    private func undoRestoreDeletedExercise(base64: String) async -> Bool {
        guard let records: [DeletedDirectSetRecord] = decodeUndoPayload(base64: base64) else { return false }
        do {
            try await trainingStore.coordinator.restoreDirectSets(records)
            onDataChanged()
            return true
        } catch { return false }
    }
}
