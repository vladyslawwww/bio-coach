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
    public let pattern: Pattern?

    public static func evaluate(
        plans: [PlannedActivityBlock],
        workouts: [WorkoutSession],
        through end: Date,
        calendar: Calendar
    ) -> Self {
        let elapsed = plans.filter {
            ($0.activityKind == .gym || $0.activityKind == .minimumViableSession) && $0.endDate <= end
        }
        .sorted { $0.startDate < $1.startDate }
        let starts = workouts.map(\.startedAt).sorted()
        var nextWorkout = starts.startIndex
        var total = Count()
        var beforeNoon = Count()
        var afterNoon = Count()
        for plan in elapsed {
            while nextWorkout < starts.endIndex, starts[nextWorkout] < plan.startDate {
                nextWorkout += 1
            }
            let matched = nextWorkout < starts.endIndex && starts[nextWorkout] < plan.endDate
            if matched {
                nextWorkout += 1
            }
            total.record(matched: matched)
            if calendar.component(.hour, from: plan.startDate) < 12 {
                beforeNoon.record(matched: matched)
            } else {
                afterNoon.record(matched: matched)
            }
        }
        let pattern = beforeNoon.planned >= 3 && afterNoon.planned >= 3
            ? Pattern(beforeNoon: beforeNoon, afterNoon: afterNoon)
            : nil
        return Self(total: total, pattern: pattern)
    }
}
