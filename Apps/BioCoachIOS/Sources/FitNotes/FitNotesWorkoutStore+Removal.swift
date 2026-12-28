import BioCoachDomain
import BioCoachPersistence
import Foundation

struct ExerciseRemovalResult {
    let succeeded: Bool
    let removedRecords: [DeletedDirectSetRecord]
}

extension FitNotesWorkoutStore {
    @discardableResult
    func removeExerciseGroup(
        _ group: FitNotesExerciseGroup,
        on date: Date? = nil,
        in trainingStore: TrainingSessionStore,
        onWorkoutSaved: @escaping () -> Void
    ) async -> ExerciseRemovalResult {
        let targetDate = date ?? selectedDate
        let targets = group.entries.map { (sessionID: $0.sessionID, setID: $0.loggedSet.id) }
        let removed: [DeletedDirectSetRecord]
        do {
            removed = targets.isEmpty
                ? []
                : try await trainingStore.coordinator.deleteDirectSets(targets)
        } catch {
            statusNotice = "Could not remove sets for \(group.exerciseName)."
            return ExerciseRemovalResult(succeeded: false, removedRecords: [])
        }
        let key = dayKey(for: targetDate)
        queuedByDay[key]?.removeAll { matchesQueuedExercise($0, group: group) }
        if !removed.isEmpty {
            onWorkoutSaved()
            let suffix = removed.count == 1 ? "" : "s"
            statusNotice = "Removed \(group.exerciseName) (\(removed.count) set\(suffix))."
        } else {
            statusNotice = "Removed \(group.exerciseName) from workout."
        }
        return ExerciseRemovalResult(succeeded: true, removedRecords: removed)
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
