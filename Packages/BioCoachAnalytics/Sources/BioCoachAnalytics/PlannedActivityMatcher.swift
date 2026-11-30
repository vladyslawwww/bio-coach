public import BioCoachDomain
public import Foundation

/// Deterministically matches imported activities to plans without awarding duplicate credit.
public struct PlannedActivityMatcher: Sendable {
    public init() {}

    public func resolve(
        plans: [PlannedActivityBlock],
        activities: [ImportedActivity],
        existingMatches: [ActivityMatch] = []
    ) -> [ActivityMatch] {
        let uniqueActivities = Dictionary(
            activities.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let orderedActivities = uniqueActivities.values.sorted {
            ($0.startedAt, $0.id.uuidString) < ($1.startedAt, $1.id.uuidString)
        }
        let existingByActivity = Dictionary(
            existingMatches.map { ($0.activityID, $0) },
            uniquingKeysWith: { _, latest in latest }
        )
        let reservedPlanIDs = Set(existingMatches.compactMap { match -> UUID? in
            guard case let .matched(planID) = match.outcome else { return nil }
            return planID
        })
        var output: [ActivityMatch] = []
        var creditedPlans = reservedPlanIDs
        for activity in orderedActivities {
            if let existing = existingByActivity[activity.id] {
                output.append(existing)
            } else {
                output.append(resolveNewActivity(
                    activity,
                    plans: plans,
                    allActivities: orderedActivities,
                    creditedPlans: &creditedPlans
                ))
            }
        }
        return output
    }

    private func resolveNewActivity(
        _ activity: ImportedActivity,
        plans: [PlannedActivityBlock],
        allActivities: [ImportedActivity],
        creditedPlans: inout Set<UUID>
    ) -> ActivityMatch {
        guard activity.source == .appleHealth, !activity.isBioCoachOwned else {
            return makeMatch(activity, outcome: .unmatched)
        }
        let candidates = matchingPlans(for: activity, in: plans)
        if activity.activityKind == .gym, !activity.hasSetDetail {
            let windowCandidates = plans.filter {
                isCompatible($0.activityKind, with: activity.activityKind)
                    && activity.startedAt >= $0.startDate
                    && activity.startedAt < $0.endDate
            }
            return makeMatch(
                activity,
                outcome: .needsReview(
                    candidatePlanIDs: windowCandidates.map(\.id),
                    reason: .liftingNeedsSetDetail
                )
            )
        }
        guard !candidates.isEmpty else { return makeMatch(activity, outcome: .unmatched) }
        let available = candidates.filter { !creditedPlans.contains($0.id) }
        guard available.count == 1 else {
            let reason: ActivityMatchOutcome.ReviewReason = available
                .isEmpty ? .alreadyCredited : .ambiguousPlan
            let reviewedPlans = available.isEmpty ? candidates : available
            return makeMatch(
                activity,
                outcome: .needsReview(
                    candidatePlanIDs: reviewedPlans.map(\.id),
                    reason: reason
                )
            )
        }
        let plan = available[0]
        guard !hasCompetingActivity(for: plan, excluding: activity.id, among: allActivities) else {
            return makeMatch(
                activity,
                outcome: .needsReview(candidatePlanIDs: [plan.id], reason: .ambiguousPlan)
            )
        }
        creditedPlans.insert(plan.id)
        return makeMatch(activity, outcome: .matched(planID: plan.id))
    }

    private func matchingPlans(
        for activity: ImportedActivity,
        in plans: [PlannedActivityBlock]
    ) -> [PlannedActivityBlock] {
        plans.filter {
            isCompatible($0.activityKind, with: activity.activityKind)
                && activity.startedAt >= $0.startDate
                && activity.startedAt < $0.endDate
                && activity.durationMinutes >= $0.durationMinutes
        }.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    private func hasCompetingActivity(
        for plan: PlannedActivityBlock,
        excluding activityID: UUID,
        among activities: [ImportedActivity]
    ) -> Bool {
        activities.contains { other in
            other.id != activityID
                && other.source == .appleHealth
                && !other.isBioCoachOwned
                && isCompatible(plan.activityKind, with: other.activityKind)
                && other.startedAt >= plan.startDate
                && other.startedAt < plan.endDate
                && other.durationMinutes >= plan.durationMinutes
        }
    }

    public func correct(
        _ match: ActivityMatch,
        activity: ImportedActivity,
        to planID: UUID,
        among plans: [PlannedActivityBlock]
    ) -> ActivityMatch? {
        guard
            match.activityID == activity.id,
            activity.source == .appleHealth,
            let plan = plans.first(where: { $0.id == planID }),
            isCompatible(plan.activityKind, with: activity.activityKind),
            activity.startedAt >= plan.startDate,
            activity.startedAt < plan.endDate,
            activity.durationMinutes >= plan.durationMinutes else { return nil }
        return match.corrected(to: planID)
    }

    private func isCompatible(
        _ planKind: PlannedActivityKind,
        with activityKind: PlannedActivityKind
    ) -> Bool {
        if activityKind == .gym {
            return planKind == .gym || planKind == .minimumViableSession
        }
        return planKind == activityKind
    }

    private func makeMatch(_ activity: ImportedActivity, outcome: ActivityMatchOutcome) -> ActivityMatch {
        ActivityMatch(id: activity.id, activityID: activity.id, source: activity.source, outcome: outcome)
    }
}
