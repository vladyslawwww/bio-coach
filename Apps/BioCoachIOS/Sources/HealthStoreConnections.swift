import BioCoachPersistence
import BioCoachSync

extension HealthStore {
    func loadSourceConnections() async {
        do {
            sourceConnections = try await sourceConnectionStore.loadState()
        } catch {
            bannerMessage = "Could not load your health connections. Nothing changed."
        }
    }

    /// Stops new sync for `source`. Retained records and provenance are preserved.
    @discardableResult
    func disconnect(_ source: HealthSource) async -> Bool {
        invalidateHealthFetches()
        let previous = sourceConnections
        sourceConnections = previous.disconnecting(source)
        do {
            sourceConnections = try await sourceConnectionStore.setDisconnected(source, true)
        } catch {
            sourceConnections = previous
            bannerMessage = "Could not change the \(source.displayName) connection. Your records are safe."
            return false
        }
        rebuildSnapshots()
        return true
    }

    /// Re-enables sync for `source`; retained + newly fetched records deduplicate by day.
    func reconnect(_ source: HealthSource, requestPermissions: Bool = true) async throws {
        if source == .appleHealth, !requestPermissions {
            let status = await dataSource.authorizationStatus()
            guard status.canQueryHealthData else { throw HealthSyncError.authorizationDenied }
            authStatus = status
        }
        invalidateHealthFetches()
        do {
            sourceConnections = try await sourceConnectionStore.setDisconnected(source, false)
        } catch {
            bannerMessage = "Could not change the \(source.displayName) connection. Your records are safe."
            throw error
        }
        if source == .appleHealth, requestPermissions {
            try await requestAuthorization()
        } else {
            await loadFitatuHistory()
            await reload()
        }
    }

    /// Removes only records owned by `source`, leaving manual and other imported records untouched.
    func removeRetainedRecords(for source: HealthSource) async throws {
        invalidateHealthFetches()
        removingHealthSources.insert(source)
        defer { removingHealthSources.remove(source) }
        switch source {
        case .appleHealth:
            try await importedHealthRepository?.removeAll(for: .appleHealth)
            importedByDayId.removeAll()
        case .fitatu:
            try await importedHealthRepository?.removeAll(for: .fitatuViaHealthKit)
            _ = try await nutritionRepository?.removeAll()
            fitatuHealthKitByDayId.removeAll()
            csvSnapshots.removeAll()
        }
        rebuildSnapshots()
    }

    func invalidateHealthFetches() {
        healthFetchGeneration.invalidate()
    }
}
