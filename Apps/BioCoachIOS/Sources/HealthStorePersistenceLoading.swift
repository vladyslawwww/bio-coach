import BioCoachPersistence

extension HealthStore {
    func reloadManualCheckInsAfterPortableImport() async {
        await loadPersistedManualRecords()
        rebuildSnapshots()
        syncDraftFromPersistedManual()
    }

    func loadPersistedManualRecords() async {
        do {
            let stored = try await repository.fetchAll()
            manualByDayId = Dictionary(uniqueKeysWithValues: stored.map { ($0.id, $0) })
        } catch {
            bannerMessage = "Failed to load saved check-ins."
        }
    }

    func loadPersistedImportedRecords() async {
        guard let importedHealthRepository else { return }
        let generation = healthFetchGeneration.current
        do {
            let appleHealth = try await importedHealthRepository.fetchAll(for: .appleHealth)
            let fitatu = try await importedHealthRepository.fetchAll(for: .fitatuViaHealthKit)
            guard healthFetchGeneration.accepts(generation) else { return }
            importedByDayId = Dictionary(uniqueKeysWithValues: appleHealth.map { ($0.id, $0) })
            fitatuHealthKitByDayId = Dictionary(uniqueKeysWithValues: fitatu.map { ($0.id, $0) })
            rebuildSnapshots()
        } catch {
            bannerMessage = "Could not load retained Apple Health records."
        }
    }
}
