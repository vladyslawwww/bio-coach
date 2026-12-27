import BioCoachDomain
import BioCoachPersistence

extension PortableBackupViewModel {
    func workoutPreview(_ record: PortableBackup.Record) -> String {
        guard
            let workout = decode(record, as: WorkoutSession.self),
            workout.source == .manualEntry || workout.source == .appleWatch
        else { return "Workout details unavailable" }
        let firstSet = workout.sets.first
            .map { " • \($0.exerciseName) \($0.loadKg.formatted()) kg × \($0.reps)" } ?? ""
        return "Workout • \(workout.durationMinutes) min • \(workout.sets.count) sets\(firstSet)"
    }
}
