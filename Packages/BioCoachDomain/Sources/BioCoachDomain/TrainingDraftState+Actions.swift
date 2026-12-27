public import Foundation

public extension TrainingDraftState {
    /// Starts a workout and applies a chosen recommendation's exercise, load, reps, and set target.
    mutating func start(
        isMinimumViableSession: Bool,
        isGymVisit: Bool = true,
        applying chosenRecommendation: TrainingRecommendation?
    ) {
        sets = []
        editingSetID = nil
        deletedSet = nil
        plannedDay = nil
        activeSlotID = nil
        muscleGroup = nil
        self.isMinimumViableSession = isMinimumViableSession
        self.isGymVisit = isGymVisit
        isActive = true
        guard let chosenRecommendation else {
            activeTarget = nil
            return
        }
        exerciseName = chosenRecommendation.exerciseName
        muscleGroup = ExerciseCatalog.match(name: chosenRecommendation.exerciseName)?.primaryMuscle
        if let suggestedLoad = chosenRecommendation.target.loadKg {
            loadKg = suggestedLoad
        }
        reps = chosenRecommendation.target.reps
        activeTarget = chosenRecommendation.target
    }

    /// Starts a workout from a mesocycle day (optionally compressed into a 15-min MVS).
    mutating func start(
        plannedDay day: MesocycleDay,
        isMinimumViableSession: Bool,
        isGymVisit: Bool = true,
        weeklyCompletedSets: [MuscleGroup: Double] = [:],
        remainingDays: [MesocycleDay] = []
    ) {
        let effectiveDay = isMinimumViableSession
            ? MesocycleEngine.compressForMVS(
                day: day,
                weeklyCompletedSets: weeklyCompletedSets,
                remainingDays: remainingDays
            )
            : day
        start(isMinimumViableSession: isMinimumViableSession, isGymVisit: isGymVisit, applying: nil)
        plannedDay = effectiveDay
        guard let firstSlot = effectiveDay.slots.first else {
            return
        }
        applyPlannedSlot(firstSlot)
    }

    /// Loads one planned mesocycle slot into the active set editor.
    mutating func applyPlannedSlot(_ slot: PlannedExerciseSlot) {
        activeSlotID = slot.id
        exerciseName = slot.exerciseName
        muscleGroup = slot.primaryMuscle
        reps = slot.minReps
        rir = slot.targetRIR
        technique = slot.preferredTechnique
        activeTarget = TrainingSetTarget(loadKg: nil, reps: slot.minReps, sets: slot.targetSets)
    }

    /// Applies a catalog exercise selection and updates the active planned slot when not editing a past set.
    mutating func selectCatalogExercise(_ definition: ExerciseDefinition) {
        exerciseName = definition.name
        muscleGroup = definition.primaryMuscle
        reps = definition.minReps
        guard editingSetID == nil, let day = plannedDay, let slotID = activeSlotID else {
            return
        }
        let updatedSlots = day.slots.map { slot -> PlannedExerciseSlot in
            guard slot.id == slotID else {
                return slot
            }
            return PlannedExerciseSlot(
                id: slot.id,
                exerciseID: definition.id,
                exerciseName: definition.name,
                primaryMuscle: definition.primaryMuscle,
                targetSets: slot.targetSets,
                minReps: definition.minReps,
                maxReps: definition.maxReps,
                targetRIR: slot.targetRIR,
                priority: slot.priority,
                preferredTechnique: slot.preferredTechnique
            )
        }
        plannedDay = MesocycleDay(id: day.id, dayIndex: day.dayIndex, title: day.title, slots: updatedSlots)
    }

    /// Logs a new set or updates the currently edited set in place.
    mutating func logSet(newID: UUID) throws {
        let id = editingSetID ?? newID
        let resolvedMuscle = ExerciseCatalog.match(name: exerciseName)?.primaryMuscle
        let set = try ExerciseSetLog(
            id: id,
            exerciseName: exerciseName,
            loadKg: loadKg,
            reps: reps,
            rir: rir,
            mindMuscleConnection: mindMuscleConnection,
            perceivedTension: perceivedTension,
            technique: technique,
            muscleGroup: resolvedMuscle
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
        loadKg = set.loadKg
        reps = set.reps
        rir = set.rir
        mindMuscleConnection = set.mindMuscleConnection
        perceivedTension = set.perceivedTension
        technique = set.technique
        muscleGroup = set.muscleGroup
        editingSetID = set.id
    }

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
        sets = []
        editingSetID = nil
        deletedSet = nil
        activeTarget = nil
        plannedDay = nil
        activeSlotID = nil
        technique = .straight
        muscleGroup = nil
    }
}
