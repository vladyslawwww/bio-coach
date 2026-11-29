import BioCoachDomain
import BioCoachSync
import Foundation
import Testing

@Test func readOnlyHealthWorkoutDoesNotDoubleCountALocalSetLog() throws {
    let start = Date(timeIntervalSince1970: 1_760_000_000)
    let workingSet = try ExerciseSetLog(
        exerciseName: "Row",
        loadKg: 30,
        reps: 10,
        rir: 2,
        mindMuscleConnection: 4,
        perceivedTension: 4
    )
    let local = WorkoutSession(startedAt: start, durationMinutes: 40, sets: [workingSet])
    let importOfLocal = WorkoutSession(
        startedAt: start + 60, durationMinutes: 42, sets: [], source: .appleHealth
    )
    let separate = WorkoutSession(
        startedAt: start + 7200, durationMinutes: 35, sets: [], source: .appleHealth
    )
    let snapshot = DailyHealthSnapshot(
        id: "synthetic",
        day: start,
        steps: 100,
        activeEnergyKcal: 20,
        workouts: [importOfLocal, separate, local]
    )
    let merged = HealthSnapshotMerger().merge([snapshot])
    #expect(merged.first?.workouts == [separate, local])
}
