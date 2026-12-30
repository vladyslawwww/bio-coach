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
        startedAt: start + 120, durationMinutes: 45, sets: [], source: .appleHealth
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

@Test func importedActivitiesAreDeduplicatedAndOrderedByID() {
    let day = Date(timeIntervalSince1970: 1_760_000_000)
    let first = ImportedActivity(
        id: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)),
        activityKind: .walk,
        startedAt: day,
        durationMinutes: 30,
        source: .appleHealth
    )
    let second = ImportedActivity(
        id: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2)),
        activityKind: .walk,
        startedAt: day,
        durationMinutes: 20,
        source: .appleHealth
    )
    let snapshot = DailyHealthSnapshot(
        id: "synthetic",
        day: day,
        steps: 100,
        activeEnergyKcal: 20,
        importedActivities: [second, first, second]
    )

    #expect(HealthSnapshotMerger().merge([snapshot]).first?.importedActivities == [first, second])
}

@Test func excludingAppleHealthWorkoutsRemovesOnlyAppleHealthWorkouts() throws {
    let start = Date(timeIntervalSince1970: 1_760_000_000)
    let workingSet = try ExerciseSetLog(
        exerciseName: "Row",
        loadKg: 30,
        reps: 10,
        rir: 2,
        mindMuscleConnection: 4,
        perceivedTension: 4
    )
    let manual = WorkoutSession(
        startedAt: start,
        durationMinutes: 40,
        sets: [workingSet],
        source: .manualEntry
    )
    let appleHealth = WorkoutSession(
        startedAt: start + 7200,
        durationMinutes: 35,
        sets: [],
        source: .appleHealth
    )
    let snapshot = DailyHealthSnapshot(
        id: "synthetic",
        day: start,
        steps: 100,
        activeEnergyKcal: 20,
        workouts: [appleHealth, manual]
    )

    let merged = HealthSnapshotMerger().merge([snapshot], excludingAppleHealthWorkouts: true)
    #expect(merged.first?.workouts == [manual])
}
