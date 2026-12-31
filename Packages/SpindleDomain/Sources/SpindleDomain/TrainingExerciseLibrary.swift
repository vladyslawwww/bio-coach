public enum TrainingExerciseLoadType: String, Codable, Equatable, Sendable {
    case bodyweight
    case externalLoad
}

public enum TrainingExerciseLoadEntry: String, Codable, Equatable, Sendable {
    case perSide
    case total
}

/// Local exercise collection that replaces edited entries and ignores duplicate names.
public struct TrainingExerciseLibrary: Codable, Equatable, Sendable {
    public private(set) var exercises: [TrainingExerciseDefinition]

    public init(exercises: [TrainingExerciseDefinition] = []) {
        self.exercises = []
        for exercise in exercises {
            save(exercise)
        }
    }

    public mutating func save(_ exercise: TrainingExerciseDefinition) {
        guard !exercise.id.isEmpty, !exercise.name.isEmpty else { return }
        let duplicateName = TrainingExerciseDefinition.normalized(exercise.name)
        let conflictsWithOther = exercises.contains {
            $0.id != exercise.id && TrainingExerciseDefinition.normalized($0.name) == duplicateName
        }
        guard !conflictsWithOther else { return }
        if let index = exercises.firstIndex(where: { $0.id == exercise.id }) {
            exercises[index] = exercise
            return
        }
        exercises.append(exercise)
    }
}
