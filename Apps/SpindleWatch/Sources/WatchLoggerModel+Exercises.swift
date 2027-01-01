import SpindleDomain
import SpindleSync

extension WatchLoggerModel {
    var recent: [RecentExercise] {
        latest()?.recentExercises ?? []
    }

    /// Exercises done lately come first, because that is usually the one wanted.
    var exerciseNames: [String] {
        let names = recent.map(\.name)
        let known = Set(names.map { $0.lowercased() })
        return names + ExerciseCatalog.all.map(\.name).filter { !known.contains($0.lowercased()) }
    }

    /// Starts from the last weight and reps of that exercise, from this session or before it.
    func choose(_ name: String) {
        if let set = draft?.sets.last(where: { $0.exerciseName == name }) {
            form = WatchSetFormState(editing: set)
        } else if let last = recent.first(where: { $0.name == name }) {
            form = WatchSetFormState(
                exerciseName: name, loadKg: last.loadKg, reps: last.reps, rir: last.rir
            )
        } else {
            form.exerciseName = name
        }
    }
}
