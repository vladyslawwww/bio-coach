import BioCoachSync
import Foundation

extension HealthStore {
    nonisolated static let appleHealthFailed = "Apple Health did not answer. What you logged is safe."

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
            // Publish today's data before backfilling the rest of the window.
            let today = try await dataSource.fetchSnapshots(from: todayStart, to: end)
            guard canApplyHealthFetch(generation) else { return }
            if !today.isEmpty {
                await retainImportedSnapshots(today)
            }

            guard canApplyHealthFetch(generation), start < todayStart else { return }
            let priorDays = try await dataSource.fetchSnapshots(
                from: start, to: todayStart.addingTimeInterval(-1)
            )
            guard canApplyHealthFetch(generation) else { return }
            if !priorDays.isEmpty {
                await retainImportedSnapshots(priorDays)
            }
        } catch {
            guard healthFetchGeneration.accepts(generation) else { return }
            bannerMessage = Self.appleHealthFailed
        }
    }

    private func canApplyHealthFetch(_ generation: UInt64) -> Bool {
        healthFetchGeneration.accepts(generation) && sourceConnections.shouldFetchAppleHealth
            && !removingHealthSources.contains(.appleHealth)
    }
}
