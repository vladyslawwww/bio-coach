import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import SwiftUI

@Observable
@MainActor
final class HealthStore {
    var authStatus: HealthAuthorizationStatus
    var snapshots: [DailyHealthSnapshot] = []
    var todaySnapshot: DailyHealthSnapshot?
    var bannerMessage: String?
    var isEditingCheckIn: Bool = false
    var isDeleted: Bool = false
    var draft: HealthCheckInDraft

    let dataSource: any HealthDataSourceProtocol
    let repository: any HealthSnapshotRepositoryProtocol
    let calendar: Calendar
    let now: @Sendable () -> Date

    var importedByDayId: [String: DailyHealthSnapshot]
    var fitatuHealthKitByDayId: [String: DailyHealthSnapshot] = [:]
    var manualByDayId: [String: DailyHealthSnapshot]
    let nutritionRepository: ImportedNutritionRepository?
    let importedHealthRepository: ImportedHealthSnapshotRepository?
    var csvSnapshots: [DailyHealthSnapshot] = []
    var nutritionDailyGoals: NutritionDailyTarget?
    var nutritionAgreement: NutritionTargetAgreement?
    var reviewedNutritionDayIDs: Set<String> = []
    var lockedNutritionTargets: [String: NutritionDailyTarget] = [:]
    var hasLoadedInitialData = false
    @ObservationIgnored var initialLoadTask: Task<Void, Never>?

    var canRefreshAppleHealth: Bool {
        hasLoadedInitialData && authStatus.canQueryHealthData && sourceConnections.shouldFetchAppleHealth
    }

    private var deletedManualBackup: DailyHealthSnapshot?
    var healthFetchGeneration = HealthSyncGeneration()
    var appleHealthBackgroundDelivery: Bool? {
        guard hasLoadedInitialData else { return nil }
        if sourceConnections.isDisconnected(.appleHealth) {
            return false
        }
        return authStatus.canQueryHealthData ? true : nil
    }

    var removingHealthSources: Set<HealthSource> = []

    /// App-level source connection state. Disconnecting stops new sync; retained records are preserved.
    var sourceConnections: HealthSourceConnectionState
    let sourceConnectionStore: any HealthSourceConnectionStoreProtocol
    let workoutDeletionTombstones: (any WorkoutDeletionTombstoneStoreProtocol)?
    var deletedWorkoutIDs: Set<UUID> = []
    var hasLoadedWorkoutDeletionTombstones: Bool

    init(
        dataSource: any HealthDataSourceProtocol,
        repository: any HealthSnapshotRepositoryProtocol,
        calendar: Calendar = .current,
        now: @escaping @Sendable () -> Date = Date.init,
        initialAuthStatus: HealthAuthorizationStatus = .notDetermined,
        initialImportedSnapshots: [DailyHealthSnapshot] = [],
        initialManualSnapshots: [DailyHealthSnapshot] = [],
        initialBannerMessage: String? = nil,
        nutritionRepository: ImportedNutritionRepository? = nil,
        importedHealthRepository: ImportedHealthSnapshotRepository? = nil,
        sourceConnectionStore: any HealthSourceConnectionStoreProtocol =
            InMemoryHealthSourceConnectionStore(),
        initialSourceConnections: HealthSourceConnectionState = .connected,
        workoutDeletionTombstones: (any WorkoutDeletionTombstoneStoreProtocol)? = nil
    ) {
        self.dataSource = dataSource
        self.repository = repository
        self.calendar = calendar
        self.now = now
        self.nutritionRepository = nutritionRepository
        self.importedHealthRepository = importedHealthRepository
        authStatus = initialAuthStatus
        bannerMessage = initialBannerMessage
        importedByDayId = Dictionary(uniqueKeysWithValues: initialImportedSnapshots.map { ($0.id, $0) })
        manualByDayId = Dictionary(uniqueKeysWithValues: initialManualSnapshots.map { ($0.id, $0) })
        self.sourceConnectionStore = sourceConnectionStore
        sourceConnections = initialSourceConnections
        self.workoutDeletionTombstones = workoutDeletionTombstones
        hasLoadedWorkoutDeletionTombstones = workoutDeletionTombstones == nil
        draft = HealthCheckInDraft()
        rebuildSnapshots()
        syncDraftFromPersistedManual()
    }

    /// Number of retained imported records for a source (not manual check-ins).
    @discardableResult
    func saveCheckIn() async -> Bool {
        let manualRecord = draft.makeManualSnapshot(
            id: currentDayId,
            day: currentDayStart,
            target: todayNutritionTarget
        )
        do {
            try await repository.upsert(manualRecord)
            manualByDayId[manualRecord.id] = manualRecord
            deletedManualBackup = nil
            isEditingCheckIn = false
            isDeleted = false
            rebuildSnapshots()
            syncDraftFromPersistedManual()
            return true
        } catch {
            bannerMessage = "Could not save check-in."
            return false
        }
    }

    func startEditing() {
        syncDraftFromPersistedManual()
        isEditingCheckIn = true
    }

    func cancelEditing() {
        syncDraftFromPersistedManual()
        isEditingCheckIn = false
    }

    func deleteCheckIn() async {
        guard let existingManual = manualByDayId[currentDayId] else { return }
        do {
            try await repository.delete(id: existingManual.id)
            deletedManualBackup = existingManual
            manualByDayId.removeValue(forKey: existingManual.id)
            isDeleted = true
            isEditingCheckIn = false
            rebuildSnapshots()
            draft = HealthCheckInDraft()
        } catch {
            bannerMessage = "Could not delete check-in."
        }
    }

    func undoDelete() async {
        guard let backup = deletedManualBackup else { return }
        do {
            try await repository.upsert(backup)
            manualByDayId[backup.id] = backup
            deletedManualBackup = nil
            isDeleted = false
            rebuildSnapshots()
            syncDraftFromPersistedManual()
        } catch {
            bannerMessage = "Could not restore check-in."
        }
    }

    @discardableResult
    func restoreManualCheckIn(dayID: String, previous: DailyHealthSnapshot?) async -> Bool {
        do {
            if let previous {
                try await repository.upsert(previous)
                manualByDayId[dayID] = previous
            } else {
                try await repository.delete(id: dayID)
                manualByDayId.removeValue(forKey: dayID)
            }
            rebuildSnapshots()
            syncDraftFromPersistedManual()
            return true
        } catch {
            bannerMessage = "Could not restore check-in."
            return false
        }
    }
}
