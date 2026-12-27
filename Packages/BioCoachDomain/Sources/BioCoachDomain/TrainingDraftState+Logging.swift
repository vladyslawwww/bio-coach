public import Foundation

public extension TrainingDraftState {
    /// Starts a workout and applies a chosen recommendation's exercise, load, reps, and set target.
    mutating func start(
        isMinimumViableSession: Bool,
        isGymVisit: Bool = true,
        venueID: String? = nil,
        applying chosenRecommendation: TrainingRecommendation?
    ) {
        plannedSession = nil
        plannedDay = nil
        activeSlotID = nil
        technique = .straight
        muscleGroup = nil
        sets = []
        machineID = nil
        swapOriginMachineID = nil
        swapOriginExerciseID = nil
        isShortened = false
        remainingTimeMinutes = nil
        revisedRemainder = []
        editingSetID = nil
        deletedSet = nil
        self.isMinimumViableSession = isMinimumViableSession
        self.isGymVisit = isGymVisit
        self.venueID = venueID
        confirmedEligibleMembershipIDs = []
        isActive = true
        guard let chosenRecommendation else {
            activeTarget = nil
            return
        }
        exerciseName = chosenRecommendation.exerciseName
        exerciseID = TrainingExerciseIdentity.id(for: chosenRecommendation.exerciseName)
        loadKg = chosenRecommendation.target.loadKg ?? 0
        reps = chosenRecommendation.target.reps
        activeTarget = chosenRecommendation.target
    }

    /// Logs a new set or updates the currently edited set in place.
    mutating func logSet(newID: UUID) throws {
        let id = editingSetID ?? newID
        let set = try ExerciseSetLog(
            id: id,
            exerciseName: exerciseName,
            exerciseID: exerciseID ?? TrainingExerciseIdentity.id(for: exerciseName),
            machineID: machineID,
            venueID: venueID,
            loadKg: loadKg,
            reps: reps,
            rir: rir,
            mindMuscleConnection: mindMuscleConnection,
            perceivedTension: perceivedTension,
            technique: technique,
            muscleGroup: ExerciseCatalog.match(name: exerciseName)?.primaryMuscle
        )
        if let index = sets.firstIndex(where: { $0.id == id }) {
            sets[index] = set
        } else {
            sets.append(set)
        }
        editingSetID = nil
        isActive = true
    }

    /// Preloads an existing logged set into the editor without removing it from the logged list.
    mutating func beginEditing(_ set: ExerciseSetLog) {
        exerciseName = set.exerciseName
        exerciseID = set.exerciseID
        machineID = set.machineID
        swapOriginMachineID = set.machineID
        swapOriginExerciseID = set.exerciseID
        loadKg = set.loadKg
        reps = set.reps
        rir = set.rir
        mindMuscleConnection = set.mindMuscleConnection
        perceivedTension = set.perceivedTension
        technique = set.technique
        muscleGroup = set.muscleGroup
        editingSetID = set.id
    }
}
