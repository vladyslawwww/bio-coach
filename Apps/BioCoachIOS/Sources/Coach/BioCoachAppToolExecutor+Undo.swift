import BioCoachDomain
import BioCoachPersistence
import Foundation

struct CoachSetUndoSnapshot: Codable, Equatable, Sendable {
    let session: WorkoutSession
    let set: ExerciseSetLog
    let index: Int?

    private enum CodingKeys: String, CodingKey { case session, set, index, sessionID, startedAt }

    init(session: WorkoutSession, set: ExerciseSetLog, index: Int? = nil) {
        self.session = session
        self.set = set
        self.index = index
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        set = try container.decode(ExerciseSetLog.self, forKey: .set)
        index = try container.decodeIfPresent(Int.self, forKey: .index)
        if let decoded = try container.decodeIfPresent(WorkoutSession.self, forKey: .session) {
            session = decoded
        } else {
            let legacyID = try container.decode(UUID.self, forKey: .sessionID)
            let legacyStart = try container.decode(Date.self, forKey: .startedAt)
            session = WorkoutSession(
                id: legacyID,
                startedAt: legacyStart,
                durationMinutes: 15,
                sets: [set],
                isGymVisit: true,
                source: .manualEntry
            )
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(session, forKey: .session)
        try container.encode(set, forKey: .set)
        try container.encodeIfPresent(index, forKey: .index)
    }
}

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
        if let wellnessRemoved = await undoWellnessOrMeasurementDelete(kind: kind, id: id) {
            return wellnessRemoved
        }
        switch kind {
        case "cancel_check_in": return CoachFollowUp.cancel(id)
        case "delete_routine": return await fitNotes.deleteRoutine(id: id)
        case "delete_plan": return await undoDeletePlan(id: id)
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
        case "restore_plan": return await undoRestorePlan(base64: value)
        case "restore_deleted_plan": return await undoRestoreDeletedPlan(base64: value)
        default: return nil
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
        do {
            let restored = try await trainingStore.coordinator.replaceDirectSet(
                snap.set,
                inSessionID: snap.session.id
            )
            onDataChanged()
            return restored != nil
        } catch { return false }
    }

    func undoRestoreDeletedSet(base64: String) async -> Bool {
        guard let snap: CoachSetUndoSnapshot = decodeUndoPayload(base64: base64) else { return false }
        let targetIndex = snap.index ?? snap.session.sets.firstIndex(where: { $0.id == snap.set.id })
        do {
            try await trainingStore.coordinator.restoreDirectSet(
                snap.set,
                templateSession: snap.session,
                atIndex: targetIndex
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
