import Foundation
import SpindleDomain

extension TrainingSessionStore {
    /// Gym words that bias recognition: shorthand plus the most recently trained exercises.
    var voiceVocabulary: [String] {
        let recent = setsNewestFirst(sessions: 20).map(\.exerciseName)
        return (["RIR", "RPE", "MVS"] + recent)
            .reduce(into: []) {
                if !$0.contains($1) {
                    $0.append($1)
                }
            }
            .prefix(30)
            .map(\.self)
    }

    /// Exercises the user has logged, saved or put on a machine. The latest use of a name decides its
    /// identity.
    var ownExercises: [NamedExercise] {
        let logged = setsNewestFirst().map { NamedExercise(name: $0.exerciseName, id: $0.exerciseID) }
        let saved = state.gyms.exerciseLibrary.map { NamedExercise(name: $0.name, id: $0.id) }
        let machines = state.gyms.venues.flatMap(\.machines).flatMap(\.exercises)
            .map { NamedExercise(name: $0.name, id: $0.id) }
        var seen: Set<String> = []
        return (logged + saved + machines).filter {
            seen.insert(TrainingExerciseIdentity.id(for: $0.name)).inserted
        }
    }

    private func setsNewestFirst(sessions limit: Int = .max) -> [ExerciseSetLog] {
        state.history.sorted { $0.startedAt > $1.startedAt }.prefix(limit).flatMap(\.sets)
    }
}
