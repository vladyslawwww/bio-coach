import Foundation
import SpindleDomain

struct CoachSetUndoSnapshot: Codable, Equatable, Sendable {
    let session: WorkoutSession
    let set: ExerciseSetLog
    let index: Int?
    /// The set after an edit, so undo can refuse if it changed again. Nil for a deleted set.
    let expected: ExerciseSetLog?

    init(session: WorkoutSession, set: ExerciseSetLog, index: Int? = nil, expected: ExerciseSetLog? = nil) {
        self.session = session
        self.set = set
        self.index = index
        self.expected = expected
    }
}

extension SpindleAppToolExecutor {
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
        do {
            try await trainingStore.coordinator.restoreDirectSet(
                snap.set,
                templateSession: snap.session,
                atIndex: snap.index
            )
            onDataChanged()
            return true
        } catch { return false }
    }
}
