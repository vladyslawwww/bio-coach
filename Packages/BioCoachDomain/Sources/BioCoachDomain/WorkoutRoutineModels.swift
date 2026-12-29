public import Foundation

/// One exercise entry inside a reusable FitNotes-style workout routine template.
public struct WorkoutRoutineExercise: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let exerciseName: String
    public let exerciseID: String?
    public let muscleGroup: MuscleGroup?
    public let defaultSets: Int
    public let defaultReps: Int
    public let maximumReps: Int?
    public let targetRIR: Int?
    public let defaultLoadKg: Double?
    public let restSeconds: Int
    public let coachingCue: String?
    public let demoImage: String?
    public let demoSource: String?
    public let demoVideo: String?

    public init(
        id: UUID = UUID(),
        exerciseName: String,
        exerciseID: String? = nil,
        muscleGroup: MuscleGroup? = nil,
        defaultSets: Int = 3,
        defaultReps: Int = 10,
        defaultLoadKg: Double? = nil,
        restSeconds: Int = 90,
        maximumReps: Int? = nil,
        targetRIR: Int? = nil,
        coachingCue: String? = nil,
        demoImage: String? = nil,
        demoSource: String? = nil,
        demoVideo: String? = nil
    ) {
        let trimmed = exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = ExerciseCatalog.match(name: trimmed)
        self.id = id
        self.exerciseName = trimmed.isEmpty ? "Exercise" : trimmed
        self.exerciseID = exerciseID ?? matched?.id
        self.muscleGroup = muscleGroup ?? matched?.primaryMuscle
        self.defaultSets = max(1, min(defaultSets, 12))
        self.defaultReps = max(1, min(defaultReps, 100))
        self.maximumReps = maximumReps.map { max(1, min(max(defaultReps, $0), 100)) }
        self.targetRIR = targetRIR.map { max(0, min($0, 10)) }
        self.defaultLoadKg = defaultLoadKg.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        self.coachingCue = coachingCue.map { String($0.prefix(480)) }
        self.demoImage = demoImage
        self.demoSource = demoSource
        self.demoVideo = demoVideo
        self.restSeconds = max(15, min(restSeconds, 600))
    }
}

/// A named reusable workout routine template (e.g., Push, Pull, Legs, 15-min MVS).
public struct WorkoutRoutine: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let exercises: [WorkoutRoutineExercise]
    public let notes: String?
    public let updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        exercises: [WorkoutRoutineExercise],
        notes: String? = nil,
        updatedAt: Date
    ) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id
        self.name = trimmed.isEmpty ? "Untitled Routine" : trimmed
        self.exercises = exercises
        self.notes = trimmedNotes?.isEmpty == true ? nil : trimmedNotes
        self.updatedAt = updatedAt
    }

    /// Creates a reusable routine by preserving unique exercise order and set counts from a logged session.
    public static func from(
        session: WorkoutSession,
        name: String,
        updatedAt: Date
    ) -> Self {
        var order: [String] = []
        var grouped: [String: [ExerciseSetLog]] = [:]
        for set in session.sets {
            let key = set.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else { continue }
            if grouped[key] == nil {
                order.append(key)
            }
            grouped[key, default: []].append(set)
        }
        let items = order.compactMap { key -> WorkoutRoutineExercise? in
            guard let sets = grouped[key], let first = sets.first else { return nil }
            let working = sets.filter { !$0.isWarmup }
            let reference = working.last ?? first
            return WorkoutRoutineExercise(
                exerciseName: first.exerciseName,
                exerciseID: first.exerciseID,
                muscleGroup: first.muscleGroup,
                defaultSets: max(1, working.isEmpty ? sets.count : working.count),
                defaultReps: reference.reps,
                defaultLoadKg: reference.loadKg > 0 ? reference.loadKg : nil,
                restSeconds: 90
            )
        }
        return Self(name: name, exercises: items, updatedAt: updatedAt)
    }
}
