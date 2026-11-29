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
            id: "2025-10-09",
            day: day,
            steps: 9100,
            activeEnergyKcal: 550,
            workouts: [workout]
        )
        let fitatuSnapshot = DailyHealthSnapshot(
            id: "2025-10-09",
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

    @Test("HealthSnapshotMerger preserves measured zero separately from missing manual metrics")
    func mergerPreservesMeasuredZeroVsMissing() {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        let manualOnly = DailyHealthSnapshot(
            id: "2025-10-09",
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            mood: MoodCheckIn(moodScore: 4, energyScore: 4, stressScore: 2),
            hasMeasuredSteps: false,
            hasMeasuredActiveEnergy: false
        )
        let mergedManual = HealthSnapshotMerger().merge([manualOnly])
        #expect(mergedManual.first?.measuredSteps == nil)
        #expect(mergedManual.first?.measuredActiveEnergyKcal == nil)
        #expect(mergedManual.first?.heart == nil)

        let hrvOnly = DailyHealthSnapshot(
            id: "2025-10-09",
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            heart: HeartMetrics(restingHeartRateBpm: nil, hrvMilliseconds: 64.0)
        )
        let mergedHrvOnly = HealthSnapshotMerger().merge([manualOnly, hrvOnly])
        #expect(mergedHrvOnly.first?.heart?.restingHeartRateBpm == nil)
        #expect(mergedHrvOnly.first?.heart?.hrvMilliseconds == 64.0)

        let measuredZero = DailyHealthSnapshot(
            id: "2025-10-09",
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            hasMeasuredSteps: true,
            hasMeasuredActiveEnergy: true
        )
        let mergedZero = HealthSnapshotMerger().merge([manualOnly, measuredZero])
        #expect(mergedZero.first?.measuredSteps == 0)
        #expect(mergedZero.first?.measuredActiveEnergyKcal == 0)
        #expect(mergedZero.first?.mood?.moodScore == 4)
    }

    @Test("HealthSnapshotMerger merges heart metrics, manual mood, and nutrition precedence")
    func mergesHeartAndManualCheckInWithPriority() {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        let apple = makeHealthSnapshot(day: day)
        let manual = makeManualSnapshot(day: day)

        let merged = HealthSnapshotMerger().merge([apple, manual])
        #expect(merged.count == 1)
        #expect(merged.first?.steps == 8500)
        #expect(merged.first?.activeEnergyKcal == 490)
        #expect(merged.first?.heart?.restingHeartRateBpm == 56.0)
        #expect(merged.first?.heart?.hrvMilliseconds == 62.0)
        #expect(merged.first?.mood?.moodScore == 4)
        #expect(merged.first?.nutrition?.source == .manualEntry)

        let fitatu = makeFitatuSnapshot(day: day)
        let mergedWithFitatu = HealthSnapshotMerger().merge([apple, manual, fitatu])
        #expect(mergedWithFitatu.first?.nutrition?.source == .fitatuViaHealthKit)
        #expect(mergedWithFitatu.first?.nutrition?.caloriesKcal == 2250)

        let fitatuImport = makeFitatuImportSnapshot(day: day)
        let mergedWithImport = HealthSnapshotMerger().merge([manual, fitatuImport])
        #expect(mergedWithImport.first?.nutrition?.source == .fitatuImport)
    }

    @Test("HealthSnapshotMerger preserves per-nutrient Fitatu precedence without dropping other sources")
    func mergesPartialFitatuWithNonFitatuCalories() {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        let fitatuProteinOnly = DailyHealthSnapshot(
            id: "2025-10-09",
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: DailyNutrition(
                measuredCaloriesKcal: nil,
                measuredProteinGrams: 145,
                measuredCarbsGrams: nil,
                measuredFatGrams: nil,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 160,
                source: .fitatuViaHealthKit
            )
        )
        let appleCaloriesOnly = DailyHealthSnapshot(
            id: "2025-10-09",
            day: day,
            steps: 7000,
            activeEnergyKcal: 420,
            nutrition: DailyNutrition(
                measuredCaloriesKcal: 600,
                measuredProteinGrams: nil,
                measuredCarbsGrams: nil,
                measuredFatGrams: nil,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 160,
                source: .appleHealth
            )
        )

        let merged = HealthSnapshotMerger().merge([fitatuProteinOnly, appleCaloriesOnly])
        let nutrition = merged.first?.nutrition
        #expect(nutrition?.measuredCaloriesKcal == 600)
        #expect(nutrition?.caloriesSource == .appleHealth)
        #expect(nutrition?.measuredProteinGrams == 145)
        #expect(nutrition?.proteinSource == .fitatuViaHealthKit)
        #expect(nutrition?.measuredCarbsGrams == nil)
        #expect(nutrition?.measuredFatGrams == nil)
        #expect(nutrition?.isMixedSource == true)
        #expect(nutrition?.hasFitatuNutrients == true)
        #expect(nutrition?.source == .appleHealth)
    }

    private func makeHealthSnapshot(day: Date) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: "2025-10-09",
            day: day,
            steps: 8500,
            activeEnergyKcal: 490,
            sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: 23.0),
            heart: HeartMetrics(restingHeartRateBpm: 56.0, hrvMilliseconds: 62.0)
        )
    }

    private func makeManualSnapshot(day: Date) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: "2025-10-09",
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: DailyNutrition(
                caloriesKcal: 2100,
                proteinGrams: 150,
                carbsGrams: 220,
                fatGrams: 65,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 160,
                source: .manualEntry
            ),
            mood: MoodCheckIn(moodScore: 4, energyScore: 3, stressScore: 2)
        )
    }

    private func makeFitatuSnapshot(day: Date) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: "2025-10-09",
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: DailyNutrition(
                caloriesKcal: 2250,
                proteinGrams: 170,
                carbsGrams: 230,
                fatGrams: 70,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 160,
                source: .fitatuViaHealthKit
            )
        )
    }

    private func makeFitatuImportSnapshot(day: Date) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: "2025-10-09",
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: DailyNutrition(
                caloriesKcal: 2200,
                proteinGrams: 160,
                carbsGrams: 210,
                fatGrams: 65,
                targetCaloriesKcal: 2400,
                targetProteinGrams: 160,
                source: .fitatuImport
            )
        )
    }
}
