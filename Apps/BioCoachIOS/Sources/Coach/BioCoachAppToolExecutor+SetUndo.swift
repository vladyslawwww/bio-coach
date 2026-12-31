import BioCoachDomain
import Foundation

struct CoachSetUndoSnapshot: Codable, Equatable, Sendable {
    let session: WorkoutSession
    let set: ExerciseSetLog
    let index: Int?
    /// The set after the edit. Nil in chats saved before undo checked for later edits.
    let expected: ExerciseSetLog?

    private enum CodingKeys: String, CodingKey { case session, set, index, expected, sessionID, startedAt }

    init(session: WorkoutSession, set: ExerciseSetLog, index: Int? = nil, expected: ExerciseSetLog? = nil) {
        self.session = session
        self.set = set
        self.index = index
        self.expected = expected
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        set = try container.decode(ExerciseSetLog.self, forKey: .set)
        index = try container.decodeIfPresent(Int.self, forKey: .index)
        expected = try container.decodeIfPresent(ExerciseSetLog.self, forKey: .expected)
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
        try container.encodeIfPresent(expected, forKey: .expected)
    }
}

extension BioCoachAppToolExecutor {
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
            let current = trainingStore.state.history.first { $0.id == snap.session.id }?.sets
                .first { $0.id == snap.set.id }
            if let expected = snap.expected, current != expected {
                return false
            }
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
}
