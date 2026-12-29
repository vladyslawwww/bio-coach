import BioCoachDomain
import BioCoachPersistence
import Foundation

struct ExerciseRemovalResult {
    let succeeded: Bool
    let removedRecords: [DeletedDirectSetRecord]
    let removedQueued: [WorkoutRoutineExercise]
}

struct RemovedExerciseUndoSnapshot: Codable, Equatable, Sendable {
    let date: Date
    let records: [DeletedDirectSetRecord]
    let queuedItems: [WorkoutRoutineExercise]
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
            return ExerciseRemovalResult(succeeded: false, removedRecords: [], removedQueued: [])
        }
        let key = dayKey(for: targetDate)
        let removedQueued = (queuedByDay[key] ?? []).filter { matchesQueuedExercise($0, group: group) }
        queuedByDay[key]?.removeAll { matchesQueuedExercise($0, group: group) }
        if !removed.isEmpty {
            onWorkoutSaved()
            let suffix = removed.count == 1 ? "" : "s"
            statusNotice = "Removed \(group.exerciseName) (\(removed.count) set\(suffix))."
        } else {
            statusNotice = "Removed \(group.exerciseName) from workout."
        }
        return ExerciseRemovalResult(
            succeeded: true,
            removedRecords: removed,
            removedQueued: removedQueued
        )
    }

    func restoreQueuedExercises(_ items: [WorkoutRoutineExercise], on date: Date) {
        guard !items.isEmpty else { return }
        let key = dayKey(for: date)
        var current = queuedByDay[key] ?? []
        for item in items where !current.contains(where: { $0.id == item.id }) {
            current.append(item)
        }
        queuedByDay[key] = current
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
