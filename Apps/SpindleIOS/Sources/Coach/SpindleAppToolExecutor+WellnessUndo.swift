import Foundation
import SpindleDomain
import SpindlePersistence

struct QuickSupplementUndoSnapshot: Codable, Equatable, Sendable {
    let logID: UUID
    let createdScheduleID: UUID
}

extension SpindleAppToolExecutor {
    func undoWellnessOrMeasurementDelete(kind: String, id: UUID) async -> Bool? {
        switch kind {
        case "delete_water":
            guard let target = wellness.snapshot.waterLogs.first(where: { $0.id == id }) else {
                return false
            }
            return await wellness.deleteWaterLog(id: target.id)
        case "delete_caffeine":
            return await wellness.deleteCaffeineLog(id: id)
        case "delete_stack_item":
            return await wellness.deleteSupplement(id: id)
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
        guard let routine: WaterRoutine = decodeUndoPayload(base64: base64) else { return false }
        return await wellness.saveWaterRoutine(routine)
    }

    private func undoRestoreCaffeinePolicy(base64: String) async -> Bool {
        guard let policy: CaffeinePolicy = decodeUndoPayload(base64: base64) else { return false }
        return await wellness.saveCaffeinePolicy(policy)
    }

    private func undoRestoreStackItem(base64: String) async -> Bool {
        guard let item: SupplementSchedule = decodeUndoPayload(base64: base64) else { return false }
        return await wellness.saveSupplement(item)
    }

    private func undoDeleteSupplementLogs(base64: String) async -> Bool {
        guard let ids: [UUID] = decodeUndoPayload(base64: base64) else { return false }
        var allRemoved = true
        for id in ids {
            guard let log = wellness.snapshot.supplementLogs.first(where: { $0.id == id }) else { continue }
            let removed = await wellness.deleteSupplementLog(id: log.id)
            allRemoved = allRemoved && removed
        }
        return allRemoved
    }

    private func undoQuickSupplement(base64: String) async -> Bool {
        guard let snap: QuickSupplementUndoSnapshot = decodeUndoPayload(base64: base64) else { return false }
        var ok = true
        if let log = wellness.snapshot.supplementLogs.first(where: { $0.id == snap.logID }) {
            ok = await wellness.deleteSupplementLog(id: log.id) && ok
        }
        let removedSchedule = await wellness.deleteSupplement(id: snap.createdScheduleID)
        return ok && removedSchedule
    }

    private func undoRestoreDeletedExercise(base64: String) async -> Bool {
        guard let snap: RemovedExerciseUndoSnapshot = decodeUndoPayload(base64: base64) else { return false }
        do {
            try await trainingStore.coordinator.restoreDirectSets(snap.records)
            fitNotes.restoreQueuedExercises(snap.queuedItems, on: snap.date)
            onDataChanged()
            return true
        } catch { return false }
    }
}
