import Foundation
import SpindleDomain
import SpindlePersistence

extension SpindleAppToolExecutor {
    func undo(payload: String) async -> Bool {
        let parts = payload.split(separator: ":", maxSplits: 2).map(String.init)
        guard let kind = parts.first else { return false }
        if kind == "delete_set", parts.count == 3 {
            return await undoDeleteSet(sessionText: parts[1], setText: parts[2])
        }
        guard parts.count == 2 else { return false }
        if kind == "restore_mesocycle" {
            return await undoMesocycle(parts[1])
        }
        if let result = await undoNewRecord(kind: kind, value: parts[1]) {
            return result
        }
        return await dispatchSingleArgUndo(kind: kind, value: parts[1])
    }

    private func dispatchSingleArgUndo(kind: String, value: String) async -> Bool {
        if let result = await undoConditioning(kind: kind, payload: value) {
            return result
        }
        if let result = await undoRecordCorrection(kind: kind, payload: value) {
            return result
        }
        if let restored = await undoRestorePayload(kind: kind, value: value) {
            return restored
        }
        guard let id = UUID(uuidString: value) else { return false }
        if let wellnessRemoved = await undoWellnessOrMeasurementDelete(kind: kind, id: id) {
            return wellnessRemoved
        }
        switch kind {
        case "cancel_check_in": return CoachFollowUp.cancel(id)
        case "delete_routine": return await fitNotes.deleteRoutine(id: id)
        case "delete_memory": return await undoDeleteMemory(id: id)
        default: return false
        }
    }

    private func undoRestorePayload(kind: String, value: String) async -> Bool? {
        if let wellnessResult = await undoWellnessOrExercisePayload(kind: kind, value: value) {
            return wellnessResult
        }
        if let progressResult = await undoProgressPayload(kind: kind, value: value) {
            return progressResult
        }
        if let result = await undoAppSetting(kind: kind, payload: value) {
            return result
        }
        switch kind {
        case "restore_daily_checkin": return await undoRestoreDailyCheckIn(base64: value)
        case "restore_set": return await undoRestoreEditedSet(base64: value)
        case "restore_deleted_set": return await undoRestoreDeletedSet(base64: value)
        case "restore_style": return await undoRestoreStyle(base64: value)
        default: return await undoPlanningPayload(kind: kind, value: value)
        }
    }

    private func undoPlanningPayload(kind: String, value: String) async -> Bool? {
        switch kind {
        case "delete_plans", "restore_plans": await undoPlanChange(kind: kind, base64: value)
        case "restore_routine_pauses": await undoRoutinePause(base64: value)
        case "restore_gym_fee": await undoGymFee(base64: value)
        default: nil
        }
    }

    private func undoRestoreDailyCheckIn(base64: String) async -> Bool {
        guard
            let snap: DailyCheckInUndoSnapshot = decodeUndoPayload(base64: base64),
            await health.restoreManualCheckIn(dayID: snap.dayID, previous: snap.previousManual)
        else { return false }
        onDataChanged()
        return true
    }

    func decodeUndoPayload<T: Decodable>(base64: String) -> T? {
        guard let data = Data(base64Encoded: base64) else { return nil }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            return nil
        }
    }
}
