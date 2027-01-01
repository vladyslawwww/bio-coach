import Foundation

public extension ExerciseSetLog {
    /// Whether this set belongs to an exercise, by catalog or saved ID, or else by name.
    func isExercise(named name: String, id: String? = nil) -> Bool {
        let wanted = Self.normalized(id ?? ExerciseCatalog.match(name: name)?.id)
        let logged = Self.normalized(exerciseID ?? ExerciseCatalog.match(name: exerciseName)?.id)
        if let wanted, wanted == logged {
            return true
        }
        return Self.normalized(exerciseName) == Self.normalized(name)
    }

    private static func normalized(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
