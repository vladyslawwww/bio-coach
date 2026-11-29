import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension HealthStore {
    func loadOnAppear() async {
        guard !hasLoadedInitialData else { return }
        hasLoadedInitialData = true
        await loadFitatuHistory()
        authStatus = await dataSource.authorizationStatus()
        await reload()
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
        let start = calendar.date(byAdding: .day, value: -29, to: todayStart) ?? todayStart
        let end = calendar.date(byAdding: .day, value: 1, to: todayStart)?
            .addingTimeInterval(-1) ?? todayStart
        do {
            let fetched = try await dataSource.fetchSnapshots(from: start, to: end)
            for snapshot in fetched {
                importedByDayId[snapshot.id] = snapshot
            }
        } catch {
            bannerMessage = "HealthKit sync paused. Tap Retry to refresh local snapshots."
        }
    }
}
