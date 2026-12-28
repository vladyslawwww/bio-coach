public import BioCoachDomain
public import Foundation

public extension PlanAdherence {
    /// Reconstructs the plan records that were in force at a historical review cutoff.
    static func plansInForce(
        currentPlans: [PlannedActivityBlock],
        changes: [ActivityPlanChange],
        through cutoff: Date
    ) -> [PlannedActivityBlock] {
        var versions = Dictionary(currentPlans.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        let histories = Dictionary(grouping: changes, by: \.planID)
        for (planID, history) in histories {
            let ordered = history.sorted { $0.changedAt < $1.changedAt }
            let versionAtCutoff: PlannedActivityBlock? = if let futureChange = ordered.first(where: {
                $0.changedAt > cutoff
            }) {
                futureChange.before
            } else if let latestChange = ordered.last(where: { $0.changedAt <= cutoff }) {
                latestChange.after
            } else {
                versions[planID]
            }
            if let versionAtCutoff {
                versions[planID] = versionAtCutoff
            } else {
                versions.removeValue(forKey: planID)
            }
        }
        return versions.values.sorted {
            ($0.startDate, $0.id.uuidString) < ($1.startDate, $1.id.uuidString)
        }
    }
}
