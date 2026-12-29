import BioCoachDomain
import BioCoachPersistence
import Foundation

struct QuickSupplementUndoSnapshot: Codable, Equatable, Sendable {
    let logID: UUID
    let createdScheduleID: UUID
}

extension BioCoachAppToolExecutor {
    func undoWellnessOrMeasurementDelete(kind: String, id: UUID) async -> Bool? {
        switch kind {
        case "delete_water":
            guard let target = wellness.snapshot.waterLogs.first(where: { $0.id == id }) else {
                return false
            }
            return await wellness.deleteWaterLog(target)
        case "delete_caffeine":
            return await wellness.deleteCaffeineLog(id: id)
        case "delete_stack_item":
            return await wellness.deleteSupplementStackItem(id: id)
        case "delete_measurement":
            let removed = await measurements.deleteCheckIn(id: id)
            if removed {
                onDataChanged()
            }
            return removed
        default:
            return nil
        }
    }

    func undoWellnessOrExercisePayload(kind: String, value: String) async -> Bool? {
        switch kind {
        case "restore_water_routine": await undoRestoreWaterRoutine(base64: value)
        case "restore_caffeine_policy": await undoRestoreCaffeinePolicy(base64: value)
        case "restore_stack_item": await undoRestoreStackItem(base64: value)
        case "delete_supplement_logs": await undoDeleteSupplementLogs(base64: value)
        case "undo_quick_supplement": await undoQuickSupplement(base64: value)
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
            guard let log = wellness.snapshot.supplementLogs.first(where: { $0.id == id }) else { continue }
            let removed = await wellness.deleteSupplementLog(log)
            allRemoved = allRemoved && removed
        }
        return allRemoved
    }

    private func undoQuickSupplement(base64: String) async -> Bool {
        guard let snap: QuickSupplementUndoSnapshot = decodeUndoPayload(base64: base64) else { return false }
        var ok = true
        if let log = wellness.snapshot.supplementLogs.first(where: { $0.id == snap.logID }) {
            ok = await wellness.deleteSupplementLog(log) && ok
        }
        let removedSchedule = await wellness.deleteSupplementStackItem(id: snap.createdScheduleID)
        return ok && removedSchedule
    }

    private func undoRestoreDeletedExercise(base64: String) async -> Bool {
        if let snap: RemovedExerciseUndoSnapshot = decodeUndoPayload(base64: base64) {
            do {
                try await trainingStore.coordinator.restoreDirectSets(snap.records)
                fitNotes.restoreQueuedExercises(snap.queuedItems, on: snap.date)
                onDataChanged()
                return true
            } catch { return false }
        }
        guard let records: [DeletedDirectSetRecord] = decodeUndoPayload(base64: base64) else { return false }
        do {
            try await trainingStore.coordinator.restoreDirectSets(records)
            onDataChanged()
            return true
        } catch { return false }
    }
}
