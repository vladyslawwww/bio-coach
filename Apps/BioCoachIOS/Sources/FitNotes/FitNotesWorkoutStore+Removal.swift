import BioCoachDomain
import Foundation

extension FitNotesWorkoutStore {
    func removeExerciseGroup(
        _ group: FitNotesExerciseGroup,
        in trainingStore: TrainingSessionStore,
        onWorkoutSaved: @escaping () -> Void
    ) async {
        let key = dayKey(for: selectedDate)
        queuedByDay[key]?.removeAll { matchesQueuedExercise($0, group: group) }
        var deletedCount = 0
        for entry in group.entries {
            do {
                try await trainingStore.coordinator.deleteDirectSet(
                    sessionID: entry.sessionID,
                    setID: entry.loggedSet.id
                )
                deletedCount += 1
            } catch {
                statusNotice = "Could not remove all sets for \(group.exerciseName)."
                return
            }
        }
        if deletedCount > 0 {
            onWorkoutSaved()
            let suffix = deletedCount == 1 ? "" : "s"
            statusNotice = "Removed \(group.exerciseName) (\(deletedCount) set\(suffix))."
        } else {
            statusNotice = "Removed \(group.exerciseName) from today's workout."
        }
    }

    private func matchesQueuedExercise(
        _ item: WorkoutRoutineExercise,
        group: FitNotesExerciseGroup
    ) -> Bool {
        if let gid = group.exerciseID, let qid = item.exerciseID {
            return gid.caseInsensitiveCompare(qid) == .orderedSame
        }
        return item.exerciseName.caseInsensitiveCompare(group.exerciseName) == .orderedSame
    }
}
