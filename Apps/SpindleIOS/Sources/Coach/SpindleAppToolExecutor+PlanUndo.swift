import Foundation
import SpindleDomain

extension SpindleAppToolExecutor {
    func undoPlanningPayload(kind: String, value: String) async -> Bool? {
        switch kind {
        case "delete_plans", "restore_plans": await undoPlanChange(kind: kind, base64: value)
        case "restore_routine_pauses": await undoRoutinePause(base64: value)
        case "restore_gym_fee": await undoGymFee(base64: value)
        default: nil
        }
    }

    func undoRestoreStyle(base64: String) async -> Bool {
        guard
            let undo: GuardedUndo<TrainingStylePreferences> = decodeUndoPayload(base64: base64),
            await undo.applies(to: loadTrainingStyleSafe())
        else { return false }
        let style = undo.previous ?? .standard
        do {
            try await styleRepository.save(style)
            fitNotes.applyTrainingStyle(style)
            return true
        } catch { return false }
    }

    func undoPlanChange(kind: String, base64: String) async -> Bool {
        do {
            if kind == "delete_plans" {
                guard let ids: [UUID] = decodeUndoPayload(base64: base64) else { return false }
                try await serializedPlanWrite {
                    for id in ids {
                        _ = try await linkedPlans.remove(id: id)
                    }
                }
            } else {
                guard let plans: [PlannedActivityBlock] = decodeUndoPayload(base64: base64) else {
                    return false
                }
                try await serializedPlanWrite { try await linkedPlans.restore(plans) }
            }
            onDataChanged()
            return true
        } catch { return false }
    }

    func undoDeleteMemory(id: UUID) async -> Bool {
        do {
            try await memoryRepository.delete(id: id)
            return true
        } catch { return false }
    }
}
