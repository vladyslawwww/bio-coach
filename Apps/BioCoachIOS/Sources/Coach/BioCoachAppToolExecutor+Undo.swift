import BioCoachDomain
import BioCoachPersistence
import Foundation

extension BioCoachAppToolExecutor {
    func undo(payload: String) async -> Bool {
        let parts = payload.split(separator: ":", maxSplits: 2).map(String.init)
        guard let kind = parts.first else { return false }
        if kind == "delete_set", parts.count == 3 {
            return await undoDeleteSet(sessionText: parts[1], setText: parts[2])
        }
        guard parts.count == 2 else { return false }
        return await dispatchSingleArgUndo(kind: kind, value: parts[1])
    }

    private func dispatchSingleArgUndo(kind: String, value: String) async -> Bool {
        if let restored = await undoRestorePayload(kind: kind, value: value) {
            return restored
        }
        guard let id = UUID(uuidString: value) else { return false }
        switch kind {
        case "delete_routine": return await fitNotes.deleteRoutine(id: id)
        case "delete_plan": return await undoDeletePlan(id: id)
        case "delete_memory": return await undoDeleteMemory(id: id)
        default: return false
        }
    }

    private func undoRestorePayload(kind: String, value: String) async -> Bool? {
        switch kind {
        case "restore_set": await undoRestoreEditedSet(base64: value)
        case "restore_deleted_set": await undoRestoreDeletedSet(base64: value)
        case "restore_style": await undoRestoreStyle(base64: value)
        case "restore_plan": await undoRestorePlan(base64: value)
        default: nil
        }
    }

    func undoDeleteSet(sessionText: String, setText: String) async -> Bool {
        guard let sID = UUID(uuidString: sessionText), let setID = UUID(uuidString: setText) else {
            return false
        }
        do {
            try await trainingStore.coordinator.deleteDirectSet(sessionID: sID, setID: setID)
            onDataChanged()
            return true
        } catch { return false }
    }

    func undoRestoreEditedSet(base64: String) async -> Bool {
        guard let snap: CoachSetUndoSnapshot = decodeUndoPayload(base64: base64) else { return false }
        let input = DirectSetInput(
            exerciseName: snap.set.exerciseName,
            exerciseID: snap.set.exerciseID,
            loadKg: snap.set.loadKg,
            reps: snap.set.reps,
            rir: snap.set.rir,
            mindMuscleConnection: snap.set.mindMuscleConnection,
            perceivedTension: snap.set.perceivedTension,
            isWarmup: snap.set.isWarmup,
            note: snap.set.note
        )
        do {
            let restored = try await trainingStore.coordinator.updateDirectSet(
                sessionID: snap.sessionID,
                setID: snap.set.id,
                input: input
            )
            onDataChanged()
            return restored != nil
        } catch { return false }
    }

    func undoRestoreDeletedSet(base64: String) async -> Bool {
        guard let snap: CoachSetUndoSnapshot = decodeUndoPayload(base64: base64) else { return false }
        do {
            try await trainingStore.coordinator.restoreDirectSet(
                snap.set,
                intoSessionID: snap.sessionID,
                startedAt: snap.startedAt
            )
            onDataChanged()
            return true
        } catch { return false }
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
