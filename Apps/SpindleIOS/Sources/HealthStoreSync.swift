import SpindleSync

extension HealthStore {
    func loadOnAppear() async {
        if let initialLoadTask {
            await initialLoadTask.value
            return
        }
        guard !hasLoadedInitialData else { return }
        let task = Task {
            await loadSourceConnections()
            await loadFitatuHistory()
            await loadNutritionPlan()
            authStatus = await dataSource.authorizationStatus()
            await reload()
            hasLoadedInitialData = true
            initialLoadTask = nil
        }
        initialLoadTask = task
        await task.value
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
        syncDraftFromPersistedManual()
    }

    func retrySync() async {
        bannerMessage = nil
        await reload()
    }
}
