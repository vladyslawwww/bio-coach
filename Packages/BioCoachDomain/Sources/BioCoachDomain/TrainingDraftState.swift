public import Foundation

/// Pure, deterministic state machine for an in-progress strength training workout draft.
public struct TrainingDraftState: Codable, Equatable, Sendable {
    public var isActive: Bool
    public var isMinimumViableSession: Bool
    public var isGymVisit: Bool
    public var venueID: String?
    public var confirmedEligibleMembershipIDs: [String]
    public var sets: [ExerciseSetLog]
    public var editingSetID: UUID?
    public var deletedSet: DeletedExerciseSet?
    public var exerciseName: String
    public var exerciseID: String?
    public var machineID: String?
    public var swapOriginMachineID: String?
    public var swapOriginExerciseID: String?
    public var loadKg: Double
    public var reps: Int
    public var rir: Int
    public var mindMuscleConnection: Int
    public var perceivedTension: Int
    public var activeTarget: TrainingSetTarget?
    public var technique: SetTechnique
    public var muscleGroup: MuscleGroup?
    public var activeSlotID: String?
    public var plannedDay: MesocycleDay?
    public var isShortened: Bool
    public var remainingTimeMinutes: Int?
    public var revisedRemainder: [TrainingExerciseRemainder]

    private enum CodingKeys: String, CodingKey {
        case isActive, isMinimumViableSession, isGymVisit, venueID, confirmedEligibleMembershipIDs
        case sets, editingSetID, deletedSet
        case exerciseName, exerciseID, machineID, swapOriginMachineID, swapOriginExerciseID, loadKg, reps,
             rir,
             mindMuscleConnection, perceivedTension, activeTarget
        case technique
        case muscleGroup
        case activeSlotID
        case plannedDay
        case isShortened, remainingTimeMinutes, revisedRemainder
    }

    public init(
        isActive: Bool = false,
        isMinimumViableSession: Bool = false,
        isGymVisit: Bool = true,
        venueID: String? = nil,
        confirmedEligibleMembershipIDs: [String] = [],
        sets: [ExerciseSetLog] = [],
        editingSetID: UUID? = nil,
        deletedSet: DeletedExerciseSet? = nil,
        exerciseName: String = "Back Squat",
        exerciseID: String? = nil,
        machineID: String? = nil,
        swapOriginMachineID: String? = nil,
        swapOriginExerciseID: String? = nil,
        loadKg: Double = 60,
        reps: Int = 8,
        rir: Int = 2,
        mindMuscleConnection: Int = 3,
        perceivedTension: Int = 3,
        activeTarget: TrainingSetTarget? = nil,
        technique: SetTechnique = .straight,
        muscleGroup: MuscleGroup? = nil,
        activeSlotID: String? = nil,
        plannedDay: MesocycleDay? = nil,
        isShortened: Bool = false,
        remainingTimeMinutes: Int? = nil,
        revisedRemainder: [TrainingExerciseRemainder] = []
    ) {
        self.isActive = isActive
        self.isMinimumViableSession = isMinimumViableSession
        self.isGymVisit = isGymVisit
        self.venueID = venueID
        self.confirmedEligibleMembershipIDs = confirmedEligibleMembershipIDs
        self.sets = sets
        self.editingSetID = editingSetID
        self.deletedSet = deletedSet
        self.exerciseName = exerciseName
        self.exerciseID = exerciseID
        self.machineID = machineID
        self.swapOriginMachineID = swapOriginMachineID
        self.swapOriginExerciseID = swapOriginExerciseID
        self.loadKg = loadKg
        self.reps = reps
        self.rir = rir
        self.mindMuscleConnection = mindMuscleConnection
        self.perceivedTension = perceivedTension
        self.activeTarget = activeTarget
        self.technique = technique
        self.muscleGroup = muscleGroup
        self.activeSlotID = activeSlotID
        self.plannedDay = plannedDay
        self.isShortened = isShortened
        self.remainingTimeMinutes = remainingTimeMinutes.map { max(0, $0) }
        self.revisedRemainder = revisedRemainder
    }

    public init(from decoder: any Decoder) throws {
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
        plannedDay = try container.decodeIfPresent(MesocycleDay.self, forKey: .plannedDay)
        isShortened = try container.decodeIfPresent(Bool.self, forKey: .isShortened) ?? false
        remainingTimeMinutes = try container.decodeIfPresent(Int.self, forKey: .remainingTimeMinutes)
        revisedRemainder = try container.decodeIfPresent(
            [TrainingExerciseRemainder].self,
            forKey: .revisedRemainder
        ) ?? []
    }

    public var canUndoDelete: Bool {
        deletedSet != nil
    }
}
