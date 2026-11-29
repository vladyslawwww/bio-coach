import BioCoachDomain
import Foundation

extension TrainingSessionStore {
    func logSet() {
        let id = editingSetID ?? UUID()
        do {
            let set = try ExerciseSetLog(
                id: id,
                exerciseName: exerciseName,
                loadKg: loadKg,
                reps: reps,
                rir: rir,
                mindMuscleConnection: mindMuscleConnection,
                perceivedTension: perceivedTension
            )
            if let index = sets.firstIndex(where: { $0.id == id }) {
                sets[index] = set
            } else {
                sets.append(set)
            }
            editingSetID = nil
            validationMessage = nil
            isActive = true
        } catch {
            validationMessage = message(for: error)
        }
    }

    func editSet(_ set: ExerciseSetLog) {
        exerciseName = set.exerciseName
        loadKg = set.loadKg
        reps = set.reps
        rir = set.rir
        mindMuscleConnection = set.mindMuscleConnection
        perceivedTension = set.perceivedTension
        editingSetID = set.id
    }

    func deleteSet(_ set: ExerciseSetLog) {
        guard let index = sets.firstIndex(where: { $0.id == set.id }) else {
            return
        }
        sets.remove(at: index)
        deletedSet = (set, index)
        if editingSetID == set.id {
            editingSetID = nil
        }
        validationMessage = nil
    }

    func undoDelete() {
        guard let deletedSet else {
            return
        }
        sets.insert(deletedSet.set, at: min(deletedSet.index, sets.count))
        self.deletedSet = nil
    }

    private func message(for error: any Error) -> String {
        guard let validation = error as? DomainValidationError else {
            return "Check the set values and try again."
        }
        switch validation {
        case .emptyExerciseName:
            return "Add an exercise name first."
        case .negativeLoad:
            return "Load cannot be negative."
        case .nonPositiveReps:
            return "Reps must be at least 1."
        case .outOfRange:
            return "Check RIR, MMC, and tension values."
        }
    }
}
