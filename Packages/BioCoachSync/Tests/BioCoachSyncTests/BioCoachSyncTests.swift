import BioCoachDomain
import BioCoachSync
import Foundation
import Testing

@Suite("BioCoachSync Deduplication")
struct BioCoachSyncTests {
    @Test("HealthSnapshotMerger prefers Fitatu nutrition and deduplicates workout IDs")
    func mergesMultiSourceSnapshotsWithoutDuplication() throws {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        let sharedWorkoutId = UUID()
        let set = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 6,
            rir: 2,
            mindMuscleConnection: 4,
            perceivedTension: 5
        )
        let workout = WorkoutSession(id: sharedWorkoutId, startedAt: day, durationMinutes: 40, sets: [set])

        let watchSnapshot = DailyHealthSnapshot(
            id: "2026-11-28",
            day: day,
            steps: 9100,
            activeEnergyKcal: 550,
            workouts: [workout]
        )
        let fitatuSnapshot = DailyHealthSnapshot(
            id: "2026-11-28",
            day: day,
            steps: 4000,
            activeEnergyKcal: 300,
            nutrition: DailyNutrition(
                caloriesKcal: 2300,
                proteinGrams: 165,
                carbsGrams: 240,
                fatGrams: 70,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 160,
                source: .fitatuViaHealthKit
            ),
            workouts: [workout]
        )

        let merged = HealthSnapshotMerger().merge([watchSnapshot, fitatuSnapshot])
        #expect(merged.count == 1)
        #expect(merged.first?.steps == 9100)
        #expect(merged.first?.workouts.count == 1)
        #expect(merged.first?.nutrition?.source == .fitatuViaHealthKit)
    }
}
