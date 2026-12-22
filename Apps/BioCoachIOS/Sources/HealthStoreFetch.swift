import BioCoachSync
import Foundation

extension HealthStore {
    func fetchImportedSnapshots() async {
        guard
            sourceConnections.shouldFetchAppleHealth,
            !removingHealthSources.contains(.appleHealth)
        else { return }
        let generation = healthFetchGeneration.beginRequest()
        let todayStart = currentDayStart
        let start = calendar.date(byAdding: .day, value: -29, to: todayStart) ?? todayStart
        let end = calendar.date(byAdding: .day, value: 1, to: todayStart)?
            .addingTimeInterval(-1) ?? todayStart
        do {
            let fetched = try await dataSource.fetchSnapshots(from: start, to: end)
            guard
                healthFetchGeneration.accepts(generation),
                sourceConnections.shouldFetchAppleHealth,
                !removingHealthSources.contains(.appleHealth)
            else { return }
            await retainImportedSnapshots(fetched)
        } catch {
            guard healthFetchGeneration.accepts(generation) else { return }
            bannerMessage = "HealthKit sync paused. Tap Retry to refresh local snapshots."
        }
    }
}
