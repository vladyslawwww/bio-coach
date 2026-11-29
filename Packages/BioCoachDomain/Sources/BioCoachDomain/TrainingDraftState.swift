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
    public var activeTarget: TrainingSetTarget?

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
        activeTarget: TrainingSetTarget? = nil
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
        self.activeTarget = activeTarget
    }

    public var canUndoDelete: Bool {
        deletedSet != nil
    }

    /// Starts a workout and applies a chosen recommendation's exercise, load, reps, and set target.
    public mutating func start(
        isMinimumViableSession: Bool,
        isGymVisit: Bool = true,
        applying chosenRecommendation: TrainingRecommendation?
    ) {
        sets = []
        editingSetID = nil
        deletedSet = nil
        self.isMinimumViableSession = isMinimumViableSession
        self.isGymVisit = isGymVisit
        isActive = true
        guard let chosenRecommendation else {
            activeTarget = nil
            return
        }
        let target = chosenRecommendation.target
        let effectiveSets = isMinimumViableSession
            ? min(target.sets, TrainingProgressionEngine.minimumViableSetCount)
            : target.sets
        exerciseName = chosenRecommendation.exerciseName
        if let suggestedLoad = target.loadKg {
            loadKg = suggestedLoad
        }
        reps = target.reps
        activeTarget = TrainingSetTarget(
            loadKg: target.loadKg,
            reps: target.reps,
            sets: effectiveSets
        )
    }

    /// Logs a new set or updates the currently edited set in place.
    public mutating func logSet(newID: UUID) throws {
        let id = editingSetID ?? newID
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
        isActive = true
    }

    /// Preloads an existing logged set into the editor without removing it from the logged list.
    public mutating func beginEditing(_ set: ExerciseSetLog) {
        exerciseName = set.exerciseName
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
        sets = []
        editingSetID = nil
        deletedSet = nil
        activeTarget = nil
    }
}
