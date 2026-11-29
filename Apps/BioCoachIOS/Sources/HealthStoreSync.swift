import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension HealthStore {
    func loadOnAppear() async {
        guard !hasLoadedInitialData else { return }
        hasLoadedInitialData = true
        await loadSourceConnections()
        await loadFitatuHistory()
        authStatus = await dataSource.authorizationStatus()
        await reload()
    }

    func requestAuthorization() async throws {
        authStatus = try await dataSource.requestAuthorization()
        if authStatus.canQueryHealthData, sourceConnections.shouldFetchAppleHealth {
            await reload()
        }
    }

    func reload() async {
        await loadPersistedManualRecords()
        if authStatus.canQueryHealthData, sourceConnections.shouldFetchAppleHealth {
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

    // MARK: - Source connection (disconnect/reconnect without losing records)

    /// Stops new sync for `source`. Retained records and provenance are preserved.
    func disconnect(_ source: HealthSource) async {
        sourceConnections = sourceConnections.disconnecting(source)
        do {
            sourceConnections = try await sourceConnectionStore.setDisconnected(source, true)
        } catch {
            bannerMessage = "Couldn't update \(source.displayName) connection. Records are unchanged."
        }
        rebuildSnapshots()
    }

    /// Re-enables sync for `source`; retained + newly fetched records deduplicate.
    func reconnect(_ source: HealthSource) async throws {
        sourceConnections = sourceConnections.connecting(source)
        do {
            sourceConnections = try await sourceConnectionStore.setDisconnected(source, false)
        } catch {
            bannerMessage = "Couldn't update \(source.displayName) connection. Records are unchanged."
            throw error
        }
        if source == .appleHealth {
            try await requestAuthorization()
        } else {
            await loadFitatuHistory()
            await reload()
        }
    }

    /// Separate removal of retained imported records. Does not disconnect and does not remove manual
    /// check-ins.
    func removeRetainedRecords(for source: HealthSource) async throws {
        switch source {
        case .appleHealth:
            importedByDayId.removeAll()
        case .fitatu:
            csvSnapshots = []
            _ = try await nutritionRepository?.removeAll()
            for (id, snapshot) in importedByDayId {
                importedByDayId[id] = HealthSourceSyncPolicy.stripFitatu(snapshot)
            }
        }
        rebuildSnapshots()
    }

    private func loadSourceConnections() async {
        do {
            sourceConnections = try await sourceConnectionStore.loadState()
        } catch {
            bannerMessage = "Couldn't load health source connections. Using current settings."
        }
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
        guard sourceConnections.shouldFetchAppleHealth else { return }
        let todayStart = currentDayStart
        let start = calendar.date(byAdding: .day, value: -29, to: todayStart) ?? todayStart
        let end = calendar.date(byAdding: .day, value: 1, to: todayStart)?
            .addingTimeInterval(-1) ?? todayStart
        do {
            let fetched = try await dataSource.fetchSnapshots(from: start, to: end)
            let filtered = HealthSourceSyncPolicy.filterIncomingFitatu(fetched, state: sourceConnections)
            for snapshot in filtered {
                upsertRetained(snapshot)
            }
        } catch {
            bannerMessage = "HealthKit sync paused. Tap Retry to refresh local snapshots."
        }
    }

    private func upsertRetained(_ snapshot: DailyHealthSnapshot) {
        if let retained = importedByDayId[snapshot.id] {
            importedByDayId[snapshot.id] = HealthSnapshotMerger().merge([retained, snapshot])
                .first ?? snapshot
        } else {
            importedByDayId[snapshot.id] = snapshot
        }
    }
}
