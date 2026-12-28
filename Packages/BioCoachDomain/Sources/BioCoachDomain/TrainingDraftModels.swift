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
