import Foundation

public extension TrainingDraftState {
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isActive = try container.decodeIfPresent(Bool.self, forKey: .isActive) ?? false
        isMinimumViableSession = try container
            .decodeIfPresent(Bool.self, forKey: .isMinimumViableSession) ?? false
        isGymVisit = try container.decodeIfPresent(Bool.self, forKey: .isGymVisit) ?? true
        venueID = try container.decodeIfPresent(String.self, forKey: .venueID)
        confirmedEligibleMembershipIDs = try container.decodeIfPresent(
            [String].self,
            forKey: .confirmedEligibleMembershipIDs
        ) ?? []
        sets = try container.decodeIfPresent([ExerciseSetLog].self, forKey: .sets) ?? []
        editingSetID = try container.decodeIfPresent(UUID.self, forKey: .editingSetID)
        deletedSet = try container.decodeIfPresent(DeletedExerciseSet.self, forKey: .deletedSet)
        exerciseName = try container.decodeIfPresent(String.self, forKey: .exerciseName) ?? "Back Squat"
        exerciseID = try container.decodeIfPresent(String.self, forKey: .exerciseID)
        machineID = try container.decodeIfPresent(String.self, forKey: .machineID)
        swapOriginMachineID = try container.decodeIfPresent(String.self, forKey: .swapOriginMachineID)
        swapOriginExerciseID = try container.decodeIfPresent(String.self, forKey: .swapOriginExerciseID)
        loadKg = try container.decodeIfPresent(Double.self, forKey: .loadKg) ?? 60
        reps = try container.decodeIfPresent(Int.self, forKey: .reps) ?? 8
        rir = try container.decodeIfPresent(Int.self, forKey: .rir) ?? 2
        mindMuscleConnection = try container.decodeIfPresent(Int.self, forKey: .mindMuscleConnection) ?? 3
        perceivedTension = try container.decodeIfPresent(Int.self, forKey: .perceivedTension) ?? 3
        activeTarget = try container.decodeIfPresent(TrainingSetTarget.self, forKey: .activeTarget)
        technique = try container.decodeIfPresent(SetTechnique.self, forKey: .technique) ?? .straight
        muscleGroup = try container.decodeIfPresent(MuscleGroup.self, forKey: .muscleGroup)
        activeSlotID = try container.decodeIfPresent(String.self, forKey: .activeSlotID)
        plannedSession = try container.decodeIfPresent(PlannedMesocycleSession.self, forKey: .plannedSession)
        plannedDay = try container.decodeIfPresent(MesocycleDay.self, forKey: .plannedDay)
        isShortened = try container.decodeIfPresent(Bool.self, forKey: .isShortened) ?? false
        remainingTimeMinutes = try container.decodeIfPresent(Int.self, forKey: .remainingTimeMinutes)
        revisedRemainder = try container.decodeIfPresent(
            [TrainingExerciseRemainder].self,
            forKey: .revisedRemainder
        ) ?? []
    }

    var canUndoDelete: Bool {
        deletedSet != nil
    }
}
