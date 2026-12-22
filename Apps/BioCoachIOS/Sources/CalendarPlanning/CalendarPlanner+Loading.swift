import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func load() async {
        guard !writes.inProgress else { return }
        do {
            try await reloadPlans()
            if plans.isEmpty, !initialPlans.isEmpty {
                for plan in initialPlans {
                    try await repository.insert(plan)
                }
                try await reloadPlans()
            }
            changes = try await repository.fetchChanges()
            await loadRoutinePauseProposal()
        } catch {
            message = "Saved plans could not be loaded."
        }
    }

    func reloadPlans() async throws {
        plans = try await repository.fetchAll()
        changes = try await repository.fetchChanges()
        let skipped = skippedPlanIDs
        overlapReasons = overlapReasons
            .filter { $0.value != Self.calendarDeletionSkipReason || skipped.contains($0.key) }
        for id in skipped where overlapReasons[id] == nil {
            overlapReasons[id] = Self.calendarDeletionSkipReason
        }
    }
}
