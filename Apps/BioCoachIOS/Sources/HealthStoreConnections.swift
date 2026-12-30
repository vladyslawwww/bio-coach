import BioCoachPersistence
import BioCoachSync

extension HealthStore {
    func loadSourceConnections() async {
        do {
            sourceConnections = try await sourceConnectionStore.loadState()
        } catch {
            bannerMessage = "Couldn't load health source connections. Using current settings."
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
            bannerMessage = "Couldn't update \(source.displayName) connection. Records are unchanged."
            return false
        }
        rebuildSnapshots()
        return true
    }

    /// Re-enables sync for `source`; retained + newly fetched records deduplicate by day.
    func reconnect(_ source: HealthSource) async throws {
        invalidateHealthFetches()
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
