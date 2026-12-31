public import Foundation

public extension TrainingDraftState {
    /// Removes a logged set and stores it for reversible one-tap undo.
    mutating func deleteSet(id: UUID) {
        guard let index = sets.firstIndex(where: { $0.id == id }) else {
            return
        }
        let removed = sets.remove(at: index)
        deletedSet = DeletedExerciseSet(set: removed, index: index)
        if editingSetID == id {
            editingSetID = nil
        }
    }

    /// Restores the last removed set at its previous position.
    mutating func undoDelete() {
        guard let deletedSet else {
            return
        }
        sets.insert(deletedSet.set, at: min(deletedSet.index, sets.count))
        self.deletedSet = nil
    }

    /// Clears the active workout draft without altering saved history.
    mutating func discard() {
        isActive = false
        isGymVisit = true
        venueID = nil
        confirmedEligibleMembershipIDs = []
        plannedSession = nil
        plannedDay = nil
        activeSlotID = nil
        technique = .straight
        muscleGroup = nil
        sets = []
        exerciseID = nil
        machineID = nil
        swapOriginMachineID = nil
        swapOriginExerciseID = nil
        editingSetID = nil
        deletedSet = nil
        activeTarget = nil
        isShortened = false
        remainingTimeMinutes = nil
        revisedRemainder = []
    }

    /// Adapts only unfinished planned work, in plan order, to the available minutes.
    mutating func shorten(remainingMinutes: Int, plannedExercises: [TrainingExercisePlan]) {
        let availableMinutes = max(0, remainingMinutes)
        var timeLeft = availableMinutes
        revisedRemainder = plannedExercises.compactMap { exercise in
            guard !exercise.exerciseName.isEmpty else { return nil }
            let completedSets = sets.count(where: { $0.exerciseName == exercise.exerciseName })
            let unfinishedSets = max(0, exercise.target.sets - completedSets)
            let setsThatFit = min(unfinishedSets, timeLeft / exercise.minutesPerSet)
            timeLeft -= setsThatFit * exercise.minutesPerSet
            guard setsThatFit > 0 else { return nil }
            return TrainingExerciseRemainder(exerciseName: exercise.exerciseName, sets: setsThatFit)
        }
        remainingTimeMinutes = availableMinutes
        isShortened = true
    }
}
