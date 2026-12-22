import BioCoachDomain
import BioCoachSync

extension HealthStore {
    func retainImportedSnapshots(_ fetched: [DailyHealthSnapshot]) async {
        let accepted = HealthSourceSyncPolicy.filterIncomingFitatu(fetched, state: sourceConnections)
        let appleHealth = accepted.map(HealthSourceSyncPolicy.stripFitatu)
        let canSaveFitatu = sourceConnections.shouldSyncFitatu && !removingHealthSources.contains(.fitatu)
        let fitatu = canSaveFitatu ? accepted.compactMap(fitatuSnapshot(from:)) : nil
        for snapshot in appleHealth {
            importedByDayId[snapshot.id] = snapshot
        }
        if let fitatu {
            for snapshot in fitatu {
                fitatuHealthKitByDayId[snapshot.id] = snapshot
            }
        }
        rebuildSnapshots()
        do {
            try await importedHealthRepository?.replace(with: appleHealth, for: .appleHealth)
            if let fitatu {
                try await importedHealthRepository?.replace(with: fitatu, for: .fitatuViaHealthKit)
            }
        } catch {
            bannerMessage = "Could not save imported health records. They remain available for this session."
        }
    }

    private func fitatuSnapshot(from snapshot: DailyHealthSnapshot) -> DailyHealthSnapshot? {
        let nutrition = snapshot.nutrition.flatMap { $0.source == .fitatuViaHealthKit ? $0 : nil }
        let workouts = snapshot.workouts.filter { $0.source == .fitatuViaHealthKit }
        guard nutrition != nil || !workouts.isEmpty else { return nil }
        return DailyHealthSnapshot(
            id: snapshot.id,
            day: snapshot.day,
            steps: 0,
            activeEnergyKcal: 0,
            nutrition: nutrition,
            workouts: workouts,
            importedActivities: snapshot.importedActivities,
            hasMeasuredSteps: false,
            hasMeasuredActiveEnergy: false
        )
    }
}
