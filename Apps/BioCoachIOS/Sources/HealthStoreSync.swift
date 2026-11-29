import BioCoachSync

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
        let generation = healthFetchGeneration.current
        authStatus = try await dataSource.requestAuthorization()
        guard
            healthFetchGeneration.accepts(generation),
            authStatus.canQueryHealthData,
            sourceConnections.shouldFetchAppleHealth
        else { return }
        await reload()
    }

    func reload() async {
        await loadPersistedManualRecords()
        await loadPersistedImportedRecords()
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
}
