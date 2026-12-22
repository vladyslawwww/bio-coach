import BioCoachSync

extension HealthStore {
    func loadOnAppear() async {
        guard !hasLoadedInitialData else { return }
        hasLoadedInitialData = true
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
        await loadWorkoutDeletionTombstones()
        await loadPersistedManualRecords()
        await loadPersistedImportedRecords()
        if authStatus.canQueryHealthData, sourceConnections.shouldFetchAppleHealth {
            await fetchImportedSnapshots()
        }
        await loadWorkoutDeletionTombstones()
        rebuildSnapshots()
        if !isEditingCheckIn {
            syncDraftFromPersistedManual()
        }
    }

    private func loadWorkoutDeletionTombstones() async {
        guard let workoutDeletionTombstones else {
            hasLoadedWorkoutDeletionTombstones = true
            return
        }
        do {
            deletedWorkoutIDs = try await Set(workoutDeletionTombstones.fetchAll().map(\.id))
            hasLoadedWorkoutDeletionTombstones = true
        } catch {
            hasLoadedWorkoutDeletionTombstones = false
            bannerMessage = "Could not load deleted workout history."
        }
    }

    func retrySync() async {
        bannerMessage = nil
        await reload()
    }
}
