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
    var nutritionAgreement: NutritionTargetAgreement?
    var reviewedNutritionDayIDs: Set<String> = []
    var lockedNutritionTargets: [String: NutritionDailyTarget] = [:]
    var hasLoadedInitialData = false
    private var deletedManualBackup: DailyHealthSnapshot?
    var healthFetchGeneration = HealthSyncGeneration()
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

    var currentDayStart: Date {
        calendar.startOfDay(for: now())
    }

    var currentDayId: String {
        DailyHealthSnapshot.dayIdentifier(for: currentDayStart, calendar: calendar)
    }

    var todayManualRecord: DailyHealthSnapshot? {
        manualByDayId[currentDayId]
    }

    var nutritionFlex: NutritionDailyTargetFlexAllocation? {
        guard let nutritionAgreement else { return nil }
        return NutritionTargetFlexPlanner.allocate(
            agreement: nutritionAgreement,
            snapshots: snapshots,
            reviewedDayIDs: reviewedNutritionDayIDs,
            lockedTargets: lockedNutritionTargets,
            today: now(),
            calendar: calendar
        )
    }

    var todayNutritionTarget: NutritionDailyTarget? {
        nutritionFlex?.targets[currentDayId]
    }

    var todayNutritionExplanation: String? {
        guard let allocation = nutritionFlex else { return nil }
        let remainder = allocation.unallocatedCaloriesKcal
        let proteinRemainder = allocation.unallocatedProteinGrams
        guard remainder != 0 || abs(proteinRemainder) > 0.01 else {
            return allocation.explanations[currentDayId]
        }
        return "Within your approved daily bounds, \(abs(remainder)) kcal and " +
            "\(Int(abs(proteinRemainder).rounded())) g protein remain unallocated this week."
    }

    var hasSavedManualCheckIn: Bool {
        todayManualRecord != nil
    }

    var isShowingRetryBanner: Bool {
        bannerMessage?.contains("Retry") == true
    }

    func isConnected(_ source: HealthSource) -> Bool {
        sourceConnections.isConnected(source)
    }

    func isDisconnected(_ source: HealthSource) -> Bool {
        sourceConnections.isDisconnected(source)
    }

    /// Number of retained imported records for a source (not manual check-ins).
    func retainedCount(for source: HealthSource) -> Int {
        switch source {
        case .appleHealth:
            importedByDayId.count
        case .fitatu:
            csvSnapshots.count + fitatuHealthKitByDayId.count
        }
    }

    func saveCheckIn() async {
        let manualRecord = draft.makeManualSnapshot(id: currentDayId, day: currentDayStart)
        do {
            try await repository.upsert(manualRecord)
            manualByDayId[manualRecord.id] = manualRecord
            deletedManualBackup = nil
            isEditingCheckIn = false
            isDeleted = false
            rebuildSnapshots()
            syncDraftFromPersistedManual()
        } catch {
            bannerMessage = "Failed to save check-in."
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
            bannerMessage = "Failed to delete check-in."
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
            bannerMessage = "Failed to restore check-in."
        }
    }

    func rebuildSnapshots() {
        let combined = Array(importedByDayId.values) + Array(manualByDayId.values)
        snapshots = HealthSnapshotMerger().merge(
            combined + Array(fitatuHealthKitByDayId.values) + csvSnapshots,
            excludingWorkoutIDs: deletedWorkoutIDs,
            excludingAppleHealthWorkouts: !hasLoadedWorkoutDeletionTombstones
        )
        todaySnapshot = snapshots.first { $0.id == currentDayId }
    }

    func loadNutritionPlan() async {
        guard let nutritionRepository else { return }
        do {
            nutritionAgreement = try await nutritionRepository.loadTargetAgreement()
            reviewedNutritionDayIDs = try await nutritionRepository.reviewedDayIDs()
            lockedNutritionTargets = try await nutritionRepository.lockedTargets()
        } catch {
            bannerMessage = "Could not load nutrition review settings."
        }
    }

    func saveNutritionAgreement(_ agreement: NutritionTargetAgreement) async {
        if let nutritionRepository {
            do {
                try await nutritionRepository.saveTargetAgreement(agreement)
            } catch {
                bannerMessage = "Could not save your weekly nutrition targets."
                return
            }
        }
        nutritionAgreement = agreement
    }

    func reviewTodayNutrition() async {
        let target = todayNutritionTarget
        if let nutritionRepository {
            do {
                reviewedNutritionDayIDs = try await nutritionRepository.reviewDay(
                    id: currentDayId,
                    target: target
                )
                if let target {
                    lockedNutritionTargets[currentDayId] = target
                }
                return
            } catch {
                bannerMessage = "Could not save this nutrition review."
                return
            }
        }
        reviewedNutritionDayIDs.insert(currentDayId)
        if let target {
            lockedNutritionTargets[currentDayId] = target
        }
    }

    func syncDraftFromPersistedManual() {
        draft = HealthCheckInDraft(from: todayManualRecord)
    }
}
