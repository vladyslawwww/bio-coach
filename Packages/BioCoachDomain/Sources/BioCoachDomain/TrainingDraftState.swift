public import Foundation

/// Editable target values while overriding a next-session recommendation.
public struct TrainingOverrideDraft: Codable, Equatable, Sendable {
    public var loadKg: Double
    public var reps: Int
    public var sets: Int

    public init(loadKg: Double = 0, reps: Int = 8, sets: Int = 3) {
        self.loadKg = loadKg.isFinite ? max(0, loadKg) : 0
        self.reps = max(1, reps)
        self.sets = max(1, sets)
    }
}

/// Removed set snapshot enabling deterministic one-tap undo before finishing a workout.
public struct DeletedExerciseSet: Codable, Equatable, Sendable {
    public let set: ExerciseSetLog
    public let index: Int

    public init(set: ExerciseSetLog, index: Int) {
        self.set = set
        self.index = max(0, index)
    }
}

/// Pure, deterministic state machine for an in-progress strength training workout draft.
public struct TrainingDraftState: Codable, Equatable, Sendable {
    public var isActive: Bool
    public var isMinimumViableSession: Bool
    public var isGymVisit: Bool
    public var sets: [ExerciseSetLog]
    public var editingSetID: UUID?
    public var deletedSet: DeletedExerciseSet?
    public var exerciseName: String
    public var loadKg: Double
    public var reps: Int
    public var rir: Int
    public var mindMuscleConnection: Int
    public var perceivedTension: Int
    public var technique: SetTechnique
    public var muscleGroup: MuscleGroup?
    public var activeTarget: TrainingSetTarget?
    public var plannedDay: MesocycleDay?
    public var activeSlotID: String?

    private enum CodingKeys: String, CodingKey {
        case isActive
        case isMinimumViableSession
        case isGymVisit
        case sets
        case editingSetID
        case deletedSet
        case exerciseName
        case loadKg
        case reps
        case rir
        case mindMuscleConnection
        case perceivedTension
        case technique
        case muscleGroup
        case activeTarget
        case plannedDay
        case activeSlotID
    }

    public init(
        isActive: Bool = false,
        isMinimumViableSession: Bool = false,
        isGymVisit: Bool = true,
        sets: [ExerciseSetLog] = [],
        editingSetID: UUID? = nil,
        deletedSet: DeletedExerciseSet? = nil,
        exerciseName: String = "Back Squat",
        loadKg: Double = 60,
        reps: Int = 8,
        rir: Int = 2,
        mindMuscleConnection: Int = 3,
        perceivedTension: Int = 3,
        technique: SetTechnique = .straight,
        muscleGroup: MuscleGroup? = nil,
        activeTarget: TrainingSetTarget? = nil,
        plannedDay: MesocycleDay? = nil,
        activeSlotID: String? = nil
    ) {
        self.isActive = isActive
        self.isMinimumViableSession = isMinimumViableSession
        self.isGymVisit = isGymVisit
        self.sets = sets
        self.editingSetID = editingSetID
        self.deletedSet = deletedSet
        self.exerciseName = exerciseName
        self.loadKg = loadKg
        self.reps = reps
        self.rir = rir
        self.mindMuscleConnection = mindMuscleConnection
        self.perceivedTension = perceivedTension
        self.technique = technique
        self.muscleGroup = muscleGroup
        self.activeTarget = activeTarget
        self.plannedDay = plannedDay
        self.activeSlotID = activeSlotID
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            isActive: container.decode(Bool.self, forKey: .isActive),
            isMinimumViableSession: container.decode(Bool.self, forKey: .isMinimumViableSession),
            isGymVisit: container.decodeIfPresent(Bool.self, forKey: .isGymVisit) ?? true,
            sets: container.decode([ExerciseSetLog].self, forKey: .sets),
            editingSetID: container.decodeIfPresent(UUID.self, forKey: .editingSetID),
            deletedSet: container.decodeIfPresent(DeletedExerciseSet.self, forKey: .deletedSet),
            exerciseName: container.decode(String.self, forKey: .exerciseName),
            loadKg: container.decode(Double.self, forKey: .loadKg),
            reps: container.decode(Int.self, forKey: .reps),
            rir: container.decode(Int.self, forKey: .rir),
            mindMuscleConnection: container.decode(Int.self, forKey: .mindMuscleConnection),
            perceivedTension: container.decode(Int.self, forKey: .perceivedTension),
            technique: container.decodeIfPresent(SetTechnique.self, forKey: .technique) ?? .straight,
            muscleGroup: container.decodeIfPresent(MuscleGroup.self, forKey: .muscleGroup),
            activeTarget: container.decodeIfPresent(TrainingSetTarget.self, forKey: .activeTarget),
            plannedDay: container.decodeIfPresent(MesocycleDay.self, forKey: .plannedDay),
            activeSlotID: container.decodeIfPresent(String.self, forKey: .activeSlotID)
        )
    }

    public var canUndoDelete: Bool {
        deletedSet != nil
    }
}
