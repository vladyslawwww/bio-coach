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

/// One unfinished exercise in the active session plan.
public struct TrainingExercisePlan: Codable, Equatable, Sendable {
    public let exerciseName: String
    public let target: TrainingSetTarget
    public let minutesPerSet: Int

    public init(exerciseName: String, target: TrainingSetTarget, minutesPerSet: Int = 3) {
        self.exerciseName = exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.target = target
        self.minutesPerSet = max(1, minutesPerSet)
    }
}

/// A planned exercise portion that fits the remaining time.
public struct TrainingExerciseRemainder: Codable, Equatable, Sendable {
    public let exerciseName: String
    public let sets: Int

    public init(exerciseName: String, sets: Int) {
        self.exerciseName = exerciseName
        self.sets = max(0, sets)
    }
}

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
    public var isShortened: Bool
    public var remainingTimeMinutes: Int?
    public var revisedRemainder: [TrainingExerciseRemainder]

    private enum CodingKeys: String, CodingKey {
        case isActive, isMinimumViableSession, isGymVisit, venueID, confirmedEligibleMembershipIDs
        case sets, editingSetID, deletedSet
        case exerciseName, exerciseID, machineID, swapOriginMachineID, swapOriginExerciseID, loadKg, reps,
             rir,
             mindMuscleConnection, perceivedTension, activeTarget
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

    /// Starts a workout and applies a chosen recommendation's exercise, load, reps, and set target.
    public mutating func start(
        isMinimumViableSession: Bool,
        isGymVisit: Bool = true,
        venueID: String? = nil,
        applying chosenRecommendation: TrainingRecommendation?
    ) {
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
        if let suggestedLoad = chosenRecommendation.target.loadKg {
            loadKg = suggestedLoad
        }
        reps = chosenRecommendation.target.reps
        activeTarget = chosenRecommendation.target
    }

    /// Logs a new set or updates the currently edited set in place.
    public mutating func logSet(newID: UUID) throws {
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
            perceivedTension: perceivedTension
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
    public mutating func beginEditing(_ set: ExerciseSetLog) {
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
        editingSetID = set.id
    }

    /// Removes a logged set and stores it for reversible one-tap undo.
    public mutating func deleteSet(id: UUID) {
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
    public mutating func undoDelete() {
        guard let deletedSet else {
            return
        }
        sets.insert(deletedSet.set, at: min(deletedSet.index, sets.count))
        self.deletedSet = nil
    }

    /// Clears the active workout draft without altering saved history.
    public mutating func discard() {
        isActive = false
        isGymVisit = true
        venueID = nil
        confirmedEligibleMembershipIDs = []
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
    public mutating func shorten(remainingMinutes: Int, plannedExercises: [TrainingExercisePlan]) {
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
