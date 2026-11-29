import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension HealthStore {
    func loadOnAppear() async {
        let rolledOver = reconcileActiveDayIfNeeded()
        if !hasLoadedInitialData {
            hasLoadedInitialData = true
            authStatus = await dataSource.authorizationStatus()
            await reload()
        } else if rolledOver {
            await reload()
        }
    }

    func requestAuthorization() async {
        do {
            authStatus = try await dataSource.requestAuthorization()
            if authStatus.canQueryHealthData {
                await reload()
            }
        } catch {
            bannerMessage = "Authorization failed. Please try again."
        }
    }

    func reload() async {
        reconcileActiveDayIfNeeded()
        await loadPersistedManualRecords()
        if authStatus.canQueryHealthData {
            await fetchImportedSnapshots()
        }
        rebuildSnapshots()
        if !isEditingCheckIn {
            syncDraftFromPersistedManual()
        }
    }

    func retrySync() async {
        bannerMessage = nil
        await reload()
    }

    private func loadPersistedManualRecords() async {
        do {
            let stored = try await repository.fetchAll()
            manualByDayId = Dictionary(uniqueKeysWithValues: stored.map { ($0.id, $0) })
        } catch {
            bannerMessage = "Failed to load saved check-ins."
        }
    }

    private func fetchImportedSnapshots() async {
        let todayStart = currentDayStart
        let start = calendar.date(byAdding: .day, value: -6, to: todayStart) ?? todayStart
        let end = calendar.date(byAdding: .day, value: 1, to: todayStart)?
            .addingTimeInterval(-1) ?? todayStart
        let refreshedIds = dayIdentifiersInRange(endingAt: todayStart)

        do {
            let fetched = try await dataSource.fetchSnapshots(from: start, to: end)
            applyCompleteImport(fetched, refreshedIds: refreshedIds)
        } catch let HealthSyncError.partialSyncFailed(partialSnapshots, _) {
            applyPartialImport(partialSnapshots)
        } catch {
            bannerMessage = "HealthKit sync paused. Tap Retry to refresh local snapshots."
        }
    }

    private func applyCompleteImport(_ fetched: [DailyHealthSnapshot], refreshedIds: Set<String>) {
        refreshedIds.forEach { importedByDayId.removeValue(forKey: $0) }
        fetched.forEach { importedByDayId[$0.id] = $0 }
        if isShowingRetryBanner {
            bannerMessage = nil
        }
    }

    private func applyPartialImport(_ partialSnapshots: [DailyHealthSnapshot]) {
        partialSnapshots.forEach { importedByDayId[$0.id] = $0 }
        bannerMessage = "HealthKit sync paused. Tap Retry to refresh local snapshots."
    }

    private func dayIdentifiersInRange(endingAt todayStart: Date) -> Set<String> {
        let days = (-6 ... 0).compactMap { calendar.date(byAdding: .day, value: $0, to: todayStart) }
        return Set(days.map { DailyHealthSnapshot.dayIdentifier(for: $0, calendar: calendar) })
    }
}
