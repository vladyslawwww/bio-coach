import SpindleSync

extension HealthStore {
    func loadOnAppear() async {
        if let initialLoadTask {
            await initialLoadTask.value
            return
        }
        guard !hasLoadedInitialData else { return }
        let task = Task {
            await loadEverything()
            hasLoadedInitialData = true
            initialLoadTask = nil
        }
        initialLoadTask = task
        await task.value
    }

    /// For a tap while the app sat in the background, maybe since yesterday.
    func loadAgain() async {
        if hasLoadedInitialData {
            await loadEverything()
        } else {
            await loadOnAppear()
        }
    }

    private func loadEverything() async {
        await loadSourceConnections()
        await loadFitatuHistory()
        await loadNutritionPlan()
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
        syncDraftFromPersistedManual()
    }

    func retrySync() async {
        bannerMessage = nil
        await reload()
    }
}
