import Foundation
import SpindleDomain
import SpindleSync
import Testing

@Suite("SpindleSync Deduplication")
struct SpindleSyncTests {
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

    @Test("AC-1: A manually corrected sleep record replaces earlier imported evidence")
    func manualSleepCorrectionTakesPriority() throws {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        let imported = DailyHealthSnapshot(
            id: "2025-10-09",
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: SleepRecord(durationHours: 5.5, bedtimeHour24: 22),
            hasMeasuredSteps: false,
            hasMeasuredActiveEnergy: false
        )
        let manualCorrection = DailyHealthSnapshot(
            id: imported.id,
            day: day,
            steps: 0,
            activeEnergyKcal: 0,
            sleep: SleepRecord(durationHours: 7.8, bedtimeHour24: 22.5),
            hasMeasuredSteps: false,
            hasMeasuredActiveEnergy: false
        )

        let merged = try #require(HealthSnapshotMerger().merge([imported, manualCorrection]).first)
        #expect(merged.sleep?.durationHours == 7.8)
    }

    @Test("AC-1: synthetic Health weigh-ins retain timestamps and Apple Health provenance")
    func fakeHealthSourceReturnsBodyMassWithoutLiveHealthKit() async throws {
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        let sample = try BodyMassSample(
            id: UUID(),
            weightKg: 71.2,
            recordedAt: start + 30,
            source: .appleHealth
        )
        let source = FakeHealthKitDataSource(initialStatus: .requestCompleted, bodyMass: [sample])

        #expect(try await source.fetchBodyMass(from: start, to: start + 60) == [sample])
        #expect(try await source.fetchBodyMass(from: start + 31, to: start + 60).isEmpty)
        #expect(try await source.fetchBodyMass(from: start + 30, to: start + 30) == [sample])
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
        let logged = HealthSnapshotMerger().merge([apple, manual, fitatu], foodLog: [fitatuImport])
        #expect(logged.count == 1)
        #expect(logged.first?.nutrition == fitatuImport.nutrition, "The food log wins, and is never added")
        #expect(logged.first?.steps == 8500)
        #expect(HealthSnapshotMerger().merge([], foodLog: [fitatuImport]).first?.id == fitatuImport.id)
    }

    @Test("What you entered beats another app's food totals, and one heart number is enough")
    func manualBeatsOtherApps() throws {
        func day(_ source: DataSourceKind, rhr: Double?, hrv: Double?) -> DailyHealthSnapshot {
            DailyHealthSnapshot(
                id: "2025-10-09",
                day: Date(timeIntervalSince1970: 1_760_000_000),
                steps: 0,
                activeEnergyKcal: 0,
                nutrition: DailyNutrition(
                    caloriesKcal: 2000,
                    proteinGrams: 100,
                    carbsGrams: 200,
                    fatGrams: 60,
                    targetCaloriesKcal: 2400,
                    targetProteinGrams: 160,
                    source: source
                ),
                heart: HeartMetrics(restingHeartRateBpm: rhr, hrvMilliseconds: hrv)
            )
        }
        let pulse = try #require(HealthSnapshotMerger().merge([
            day(.appleHealth, rhr: 55, hrv: nil), day(.manualEntry, rhr: nil, hrv: nil),
        ]).first)
        #expect(pulse.nutrition?.source == .manualEntry)
        #expect(pulse.heart == HeartMetrics(restingHeartRateBpm: 55, hrvMilliseconds: nil))
        let variability = HealthSnapshotMerger().merge([day(.appleHealth, rhr: nil, hrv: 60)]).first
        #expect(variability?.heart?.hrvMilliseconds == 60)
        #expect(HealthSnapshotMerger().merge([day(.appleHealth, rhr: nil, hrv: nil)]).first?.heart == nil)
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

@Test("Health history includes the exact last requested day")
func fakeHealthRangeIncludesFinalDay() async throws {
    let day = Date(timeIntervalSince1970: 1_760_000_000)
    let snapshot = DailyHealthSnapshot(id: "last-day", day: day, steps: 3, activeEnergyKcal: 4)
    let source = FakeHealthKitDataSource(initialStatus: .requestCompleted, snapshots: [snapshot])
    let fetched = try await source.fetchSnapshots(from: day.addingTimeInterval(-86400), to: day)
    #expect(fetched == [snapshot])
}
