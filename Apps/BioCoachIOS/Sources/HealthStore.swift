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
    var validationError: String?
    var isEditingCheckIn: Bool = false
    var isDeleted: Bool = false
    var draft: HealthCheckInDraft

    let dataSource: any HealthDataSourceProtocol
    let repository: any HealthSnapshotRepositoryProtocol
    let calendar: Calendar
    let locale: Locale
    let now: @Sendable () -> Date

    var importedByDayId: [String: DailyHealthSnapshot]
    var manualByDayId: [String: DailyHealthSnapshot]
    var hasLoadedInitialData = false
    private(set) var activeDayId: String
    private var deletedManualBackup: DailyHealthSnapshot?

    init(
        dataSource: any HealthDataSourceProtocol,
        repository: any HealthSnapshotRepositoryProtocol,
        calendar: Calendar = .current,
        locale: Locale = .current,
        now: @escaping @Sendable () -> Date = Date.init,
        initialAuthStatus: HealthAuthorizationStatus = .notDetermined,
        initialImportedSnapshots: [DailyHealthSnapshot] = [],
        initialManualSnapshots: [DailyHealthSnapshot] = [],
        initialBannerMessage: String? = nil
    ) {
        self.dataSource = dataSource
        self.repository = repository
        self.calendar = calendar
        self.locale = locale
        self.now = now
        authStatus = initialAuthStatus
        bannerMessage = initialBannerMessage
        importedByDayId = Dictionary(uniqueKeysWithValues: initialImportedSnapshots.map { ($0.id, $0) })
        manualByDayId = Dictionary(uniqueKeysWithValues: initialManualSnapshots.map { ($0.id, $0) })
        activeDayId = DailyHealthSnapshot.dayIdentifier(
            for: calendar.startOfDay(for: now()),
            calendar: calendar
        )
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

    @discardableResult
    func reconcileActiveDayIfNeeded() -> Bool {
        let latestDayId = currentDayId
        guard latestDayId != activeDayId else {
            return false
        }
        activeDayId = latestDayId
        isDeleted = false
        deletedManualBackup = nil
        isEditingCheckIn = false
        validationError = nil
        rebuildSnapshots()
        syncDraftFromPersistedManual()
        return true
    }

    func saveCheckIn() async {
        let targetDayStart = currentDayStart
        let targetDayId = DailyHealthSnapshot.dayIdentifier(for: targetDayStart, calendar: calendar)
        let manualRecord: DailyHealthSnapshot
        switch draft.buildManualSnapshot(id: targetDayId, day: targetDayStart, locale: locale) {
        case let .failure(error):
            validationError = error.message
            return
        case let .success(record):
            validationError = nil
            manualRecord = record
        }
        do {
            try await repository.upsert(manualRecord)
            manualByDayId[targetDayId] = manualRecord
            if currentDayId == targetDayId {
                activeDayId = targetDayId
                deletedManualBackup = nil
                isEditingCheckIn = false
                isDeleted = false
                rebuildSnapshots()
                syncDraftFromPersistedManual()
            } else {
                reconcileActiveDayIfNeeded()
            }
        } catch {
            bannerMessage = "Failed to save check-in."
        }
    }

    func startEditing() {
        validationError = nil
        syncDraftFromPersistedManual()
        isEditingCheckIn = true
    }

    func cancelEditing() {
        validationError = nil
        syncDraftFromPersistedManual()
        isEditingCheckIn = false
    }

    func deleteCheckIn() async {
        let targetDayId = currentDayId
        guard let existingManual = manualByDayId[targetDayId] else { return }
        do {
            try await repository.delete(id: targetDayId)
            manualByDayId.removeValue(forKey: targetDayId)
            if currentDayId == targetDayId {
                activeDayId = targetDayId
                deletedManualBackup = existingManual
                isDeleted = true
                isEditingCheckIn = false
                validationError = nil
                rebuildSnapshots()
                draft = HealthCheckInDraft()
            } else {
                reconcileActiveDayIfNeeded()
            }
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
            validationError = nil
            rebuildSnapshots()
            syncDraftFromPersistedManual()
        } catch {
            bannerMessage = "Failed to restore check-in."
        }
    }

    func rebuildSnapshots() {
        let combined = Array(importedByDayId.values) + Array(manualByDayId.values)
        snapshots = HealthSnapshotMerger().merge(combined)
        todaySnapshot = snapshots.first { $0.id == currentDayId }
    }

    func syncDraftFromPersistedManual() {
        draft = HealthCheckInDraft(from: todayManualRecord, locale: locale)
    }
}
