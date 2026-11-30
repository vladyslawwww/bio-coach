public import BioCoachDomain
public import Foundation

/// Comparison of elapsed strength plans with workouts that started during their scheduled windows.
public struct PlanAdherence: Equatable, Sendable {
    public struct Count: Equatable, Sendable {
        public fileprivate(set) var planned = 0
        public fileprivate(set) var completed = 0

        fileprivate mutating func record(matched: Bool) {
            planned += 1
            if matched {
                completed += 1
            }
        }
    }

    public struct Pattern: Equatable, Sendable {
        public let beforeNoon: Count
        public let afterNoon: Count
    }

    public let total: Count
    public let movement: Count
    public let customCommitments: Count
    public let pattern: Pattern?

    /// Reconstructs the plan records that were in force at a historical review cutoff.
    public static func plansInForce(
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

    public static func evaluate(
        plans: [PlannedActivityBlock],
        workouts: [WorkoutSession],
        matches: [ActivityMatch] = [],
        through end: Date,
        calendar: Calendar
    ) -> Self {
        let elapsed = plans.filter {
            ($0.activityKind == .gym || $0.activityKind == .minimumViableSession) && $0.endDate <= end
        }
        .sorted { $0.startDate < $1.startDate }
        let elapsedMovement = plans.filter {
            ($0.activityKind == .walk || $0.activityKind == .conditioning) && $0.endDate <= end
        }
        let starts = workouts.filter {
            $0.source != .appleHealth || !$0.sets.isEmpty
        }.map(\.startedAt).sorted()
        let matchedPlanIDs = Set(matches.compactMap { match -> UUID? in
            guard case let .matched(planID) = match.outcome else { return nil }
            return planID
        })
        var nextWorkout = starts.startIndex
        var total = Count()
        var movement = Count()
        var beforeNoon = Count()
        var afterNoon = Count()
        for plan in elapsed {
            while nextWorkout < starts.endIndex, starts[nextWorkout] < plan.startDate {
                nextWorkout += 1
            }
            let canUseWorkout = plan.activityKind == .gym || plan.activityKind == .minimumViableSession
            let workoutMatched = canUseWorkout && nextWorkout < starts.endIndex && starts[nextWorkout] < plan
                .endDate
            if workoutMatched {
                nextWorkout += 1
            }
            let matched = matchedPlanIDs.contains(plan.id) || workoutMatched
            total.record(matched: matched)
            if calendar.component(.hour, from: plan.startDate) < 12 {
                beforeNoon.record(matched: matched)
            } else {
                afterNoon.record(matched: matched)
            }
        }
        for plan in elapsedMovement {
            movement.record(matched: matchedPlanIDs.contains(plan.id))
        }
        let customCommitments = customAdherence(plans: plans, matches: matchedPlanIDs, through: end)
        let pattern = beforeNoon.planned >= 3 && afterNoon.planned >= 3
            ? Pattern(beforeNoon: beforeNoon, afterNoon: afterNoon)
            : nil
        return Self(total: total, movement: movement, customCommitments: customCommitments, pattern: pattern)
    }

    private static func customAdherence(
        plans: [PlannedActivityBlock],
        matches: Set<UUID>,
        through end: Date
    ) -> Count {
        var count = Count()
        for plan in plans where plan.activityKind == .custom && plan.endDate <= end {
            count.record(matched: matches.contains(plan.id))
        }
        return count
    }
}
