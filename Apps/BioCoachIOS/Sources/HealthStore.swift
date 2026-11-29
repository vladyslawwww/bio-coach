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
    var manualByDayId: [String: DailyHealthSnapshot]
    let nutritionRepository: ImportedNutritionRepository?
    var csvSnapshots: [DailyHealthSnapshot] = []
    var hasLoadedInitialData = false
    private var deletedManualBackup: DailyHealthSnapshot?

    init(
        dataSource: any HealthDataSourceProtocol,
        repository: any HealthSnapshotRepositoryProtocol,
        calendar: Calendar = .current,
        now: @escaping @Sendable () -> Date = Date.init,
        initialAuthStatus: HealthAuthorizationStatus = .notDetermined,
        initialImportedSnapshots: [DailyHealthSnapshot] = [],
        initialManualSnapshots: [DailyHealthSnapshot] = [],
        initialBannerMessage: String? = nil,
        nutritionRepository: ImportedNutritionRepository? = nil
    ) {
        self.dataSource = dataSource
        self.repository = repository
        self.calendar = calendar
        self.now = now
        self.nutritionRepository = nutritionRepository
        authStatus = initialAuthStatus
        bannerMessage = initialBannerMessage
        importedByDayId = Dictionary(uniqueKeysWithValues: initialImportedSnapshots.map { ($0.id, $0) })
        manualByDayId = Dictionary(uniqueKeysWithValues: initialManualSnapshots.map { ($0.id, $0) })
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

    var hasSavedManualCheckIn: Bool {
        todayManualRecord != nil
    }

    var isShowingRetryBanner: Bool {
        bannerMessage?.contains("Retry") == true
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
        snapshots = HealthSnapshotMerger().merge(combined + csvSnapshots)
        todaySnapshot = snapshots.first { $0.id == currentDayId }
    }

    func syncDraftFromPersistedManual() {
        draft = HealthCheckInDraft(from: todayManualRecord)
    }
}
