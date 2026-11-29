import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import SwiftUI

@Observable
@MainActor
final class HealthStore {
    var authStatus: HealthAuthorizationStatus
    var snapshots: [DailyHealthSnapshot]
    var todaySnapshot: DailyHealthSnapshot?
    var bannerMessage: String?
    var isEditingCheckIn: Bool = false
    var isDeleted: Bool = false
    var deletedSnapshotBackup: DailyHealthSnapshot?

    var manualMood: Int = 4
    var manualEnergy: Int = 4
    var manualStress: Int = 2
    var manualCalories: Int = 2200
    var manualProtein: Double = 160.0

    private let dataSource: any HealthDataSourceProtocol
    private let repository: any HealthSnapshotRepositoryProtocol
    private let dayId = "2026-11-28"

    init(
        scenario: AppLaunchScenario,
        dataSource: (any HealthDataSourceProtocol)? = nil,
        repository: (any HealthSnapshotRepositoryProtocol)? = nil
    ) {
        authStatus = scenario.initialAuthStatus
        snapshots = scenario.initialSnapshots
        todaySnapshot = scenario.initialSnapshots.first { $0.id == "2026-11-28" }
        bannerMessage = scenario.bannerMessage

        let defaultRepo = repository ?? InMemoryHealthSnapshotRepository(initial: scenario.initialSnapshots)
        let defaultDataSource = dataSource ?? FakeHealthKitDataSource(
            initialStatus: scenario.initialAuthStatus,
            snapshots: scenario.initialSnapshots
        )
        self.repository = defaultRepo
        self.dataSource = defaultDataSource

        if let mood = todaySnapshot?.mood {
            manualMood = mood.moodScore
            manualEnergy = mood.energyScore
            manualStress = mood.stressScore
        }
        if let nutrition = todaySnapshot?.nutrition {
            manualCalories = nutrition.caloriesKcal
            manualProtein = nutrition.proteinGrams
        }
    }

    func requestAuthorization() async {
        do {
            authStatus = try await dataSource.requestAuthorization()
            if authStatus == .sharingAuthorized {
                await reload()
            }
        } catch {
            bannerMessage = "Authorization failed. Please try again."
        }
    }

    func reload() async {
        let calendar = Calendar.current
        let today = Date(timeIntervalSince1970: 1_760_000_000)
        let start = calendar.date(byAdding: .day, value: -7, to: today) ?? today
        do {
            let fetched = try await dataSource.fetchSnapshots(from: start, to: today)
            snapshots = HealthSnapshotMerger().merge(snapshots + fetched)
            todaySnapshot = snapshots.first { $0.id == dayId }
        } catch {
            bannerMessage = "HealthKit sync paused. Tap Retry to refresh local snapshots."
        }
    }

    func saveCheckIn() async {
        let day = Date(timeIntervalSince1970: 1_760_000_000)
        let mood = MoodCheckIn(moodScore: manualMood, energyScore: manualEnergy, stressScore: manualStress)
        let nutrition = todaySnapshot?.nutrition ?? DailyNutrition(
            caloriesKcal: manualCalories,
            proteinGrams: manualProtein,
            carbsGrams: 200,
            fatGrams: 60,
            targetCaloriesKcal: 2400,
            targetProteinGrams: 160,
            source: .manualEntry
        )

        let updated = DailyHealthSnapshot(
            id: dayId,
            day: day,
            steps: todaySnapshot?.steps ?? 8000,
            activeEnergyKcal: todaySnapshot?.activeEnergyKcal ?? 500,
            sleep: todaySnapshot?.sleep ?? SleepRecord(durationHours: 7.5, bedtimeHour24: 23.0),
            nutrition: nutrition,
            mood: mood,
            workouts: todaySnapshot?.workouts ?? [],
            heart: todaySnapshot?.heart ?? HeartMetrics(restingHeartRateBpm: 56.0, hrvMilliseconds: 65.0)
        )

        do {
            try await repository.upsert(updated)
            todaySnapshot = updated
            isEditingCheckIn = false
            isDeleted = false
        } catch {
            bannerMessage = "Failed to save check-in."
        }
    }

    func startEditing() {
        isEditingCheckIn = true
    }

    func cancelEditing() {
        isEditingCheckIn = false
    }

    func deleteCheckIn() async {
        deletedSnapshotBackup = todaySnapshot
        do {
            try await repository.delete(id: dayId)
            todaySnapshot = nil
            isDeleted = true
            isEditingCheckIn = false
        } catch {
            bannerMessage = "Failed to delete check-in."
        }
    }

    func undoDelete() async {
        guard let backup = deletedSnapshotBackup else { return }
        do {
            try await repository.upsert(backup)
            todaySnapshot = backup
            isDeleted = false
        } catch {
            bannerMessage = "Failed to restore check-in."
        }
    }

    func retrySync() async {
        bannerMessage = nil
        await reload()
    }
}
