public extension TrainingDraftState {
    /// Starts a workout from a mesocycle day (optionally compressed into a 15-min MVS).
    mutating func start(
        plannedDay day: MesocycleDay,
        context: PlannedMesocycleSession? = nil,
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
        start(
            isMinimumViableSession: isMinimumViableSession,
            isGymVisit: isGymVisit,
            venueID: venueID,
            applying: nil
        )
        plannedSession = context
        plannedDay = effectiveDay
        guard let firstSlot = effectiveDay.slots.first else {
            return
        }
        applyPlannedSlot(firstSlot)
    }

    /// Loads one planned mesocycle slot into the active set editor.
    mutating func applyPlannedSlot(_ slot: PlannedExerciseSlot) {
        swapOriginMachineID = nil
        swapOriginExerciseID = nil
        activeSlotID = slot.id
        exerciseName = slot.exerciseName
        machineID = nil
        exerciseID = TrainingExerciseIdentity.id(for: exerciseName)
        muscleGroup = slot.primaryMuscle
        reps = slot.minReps
        rir = slot.targetRIR
        technique = slot.preferredTechnique
        activeTarget = TrainingSetTarget(loadKg: nil, reps: slot.minReps, sets: slot.targetSets)
    }

    /// Applies a catalog exercise selection and updates the active planned slot when not editing a past set.
    mutating func selectCatalogExercise(_ definition: ExerciseDefinition) {
        swapOriginMachineID = nil
        swapOriginExerciseID = nil
        exerciseName = definition.name
        machineID = nil
        exerciseID = TrainingExerciseIdentity.id(for: exerciseName)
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
}
