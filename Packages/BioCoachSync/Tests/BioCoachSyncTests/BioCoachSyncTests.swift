import BioCoachDomain
import Foundation
import Testing

// WHITEBOX: Verify internal HealthKit calculation helpers for sleep and heart metrics
@testable import BioCoachSync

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

    @Test("HealthSnapshotMerger merges heart metrics, manual mood, and preserves nutrition priority")
    func mergesHeartAndManualCheckInWithPriority() {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        let apple = makeHealthSnapshot(day: day)
        let manual = makeManualSnapshot(day: day)

        let merged = HealthSnapshotMerger().merge([apple, manual])
        #expect(merged.count == 1)
        guard let first = merged.first else {
            Issue.record("Expected 1 merged snapshot")
            return
        }
        #expect(first.steps == 8500)
        #expect(first.activeEnergyKcal == 490)
        #expect(first.heart?.restingHeartRateBpm == 56.0)
        #expect(first.heart?.hrvMilliseconds == 62.0)
        #expect(first.mood?.moodScore == 4)
        #expect(first.nutrition?.source == .manualEntry)

        let fitatu = makeFitatuSnapshot(day: day)
        let mergedWithFitatu = HealthSnapshotMerger().merge([apple, manual, fitatu])
        #expect(mergedWithFitatu.first?.nutrition?.source == .fitatuViaHealthKit)
        #expect(mergedWithFitatu.first?.nutrition?.caloriesKcal == 2250)
    }

    @Test("HealthSnapshotMerger respects Fitatu import priority and handles bare snapshots")
    func nutritionPriorityAndBareSnapshots() {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        let manual = makeManualSnapshot(day: day)
        let fitatuImport = DailyHealthSnapshot(
            id: "2026-11-28",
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
        let mergedWithImport = HealthSnapshotMerger().merge([manual, fitatuImport])
        #expect(mergedWithImport.first?.nutrition?.source == .fitatuImport)

        let bare = DailyHealthSnapshot(id: "2026-11-28", day: day, steps: 1000, activeEnergyKcal: 50)
        let mergedBare = HealthSnapshotMerger().merge([bare])
        #expect(mergedBare.first?.heart == nil)
    }

    @Test("FakeHealthKitDataSource models permission transition and fetching")
    func fakeHealthKitDataSourceTransitions() async throws {
        let fake = FakeHealthKitDataSource(initialStatus: .notDetermined)
        #expect(await fake.authorizationStatus() == .notDetermined)

        let requested = try await fake.requestAuthorization()
        #expect(requested == .sharingAuthorized)
        #expect(await fake.requestAuthorizationCallCount == 1)

        let boundaryDate = Date(timeIntervalSince1970: 1_761_000_000)
        let testSnapshot = DailyHealthSnapshot(
            id: "2026-11-28",
            day: boundaryDate,
            steps: 5000,
            activeEnergyKcal: 300
        )
        await fake.setSnapshots([testSnapshot])

        let fetched = try await fake.fetchSnapshots(
            from: Date(timeIntervalSince1970: 1_759_000_000),
            to: boundaryDate
        )
        #expect(fetched.count == 1)

        await fake.setStatus(.sharingDenied)
        let deniedFetched = try await fake.fetchSnapshots(
            from: Date(timeIntervalSince1970: 1_759_000_000),
            to: boundaryDate
        )
        #expect(deniedFetched.isEmpty)

        await fake.setSimulatedError(.authorizationDenied)
        await #expect(throws: HealthSyncError.authorizationDenied) {
            _ = try await fake.requestAuthorization()
        }
    }

    #if canImport(HealthKit)
        @Test("HealthKitHeartQuery and HealthKitSleepQuery calculations handle boundary metrics")
        func healthKitQueryCalculations() {
            #expect(HealthKitHeartQuery.makeMetrics(rhr: 55.0, hrv: nil)?.restingHeartRateBpm == 55.0)
            #expect(HealthKitHeartQuery.makeMetrics(rhr: nil, hrv: 65.0)?.hrvMilliseconds == 65.0)
            #expect(HealthKitHeartQuery.makeMetrics(rhr: nil, hrv: nil) == nil)

            let bedtime = HealthKitSleepQuery.computeBedtimeHour(hour: 22.0, minute: 30.0)
            #expect(bedtime == 22.5)
            #expect(HealthKitSleepQuery.computeSleepRecord(from: []) == nil)
        }
    #endif

    private func makeHealthSnapshot(day: Date) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: "2026-11-28",
            day: day,
            steps: 8500,
            activeEnergyKcal: 490,
            sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: 23.0),
            heart: HeartMetrics(restingHeartRateBpm: 56.0, hrvMilliseconds: 62.0)
        )
    }

    private func makeManualSnapshot(day: Date) -> DailyHealthSnapshot {
        DailyHealthSnapshot(
            id: "2026-11-28",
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
            id: "2026-11-28",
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
}
