import BioCoachDomain
import Foundation

enum StrengthTrend {
    static func changes(in snapshots: [DailyHealthSnapshot]) -> [String: Double] {
        var previousEstimates: [String: Double] = [:]
        var changes: [String: Double] = [:]
        for snapshot in snapshots {
            let estimates = strongestSets(in: snapshot)
            let relativeChanges = estimates.keys.sorted().compactMap { exercise -> Double? in
                guard let previous = previousEstimates[exercise], let estimate = estimates[exercise] else {
                    return nil
                }
                let change = (estimate - previous) / previous
                return change.isFinite ? change : nil
            }
            if !relativeChanges.isEmpty {
                changes[snapshot.id] = relativeChanges.reduce(0, +) / Double(relativeChanges.count)
            }
            previousEstimates.merge(estimates) { _, latest in latest }
        }
        return changes
    }

    private static func strongestSets(in snapshot: DailyHealthSnapshot) -> [String: Double] {
        var estimates: [String: Double] = [:]
        for set in snapshot.workouts.flatMap(\.sets) {
            let estimate = set.estimatedOneRepMaxKg
            guard estimate.isFinite, estimate > 0 else { continue }
            let name = set.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            estimates[name] = max(estimates[name] ?? 0, estimate)
        }
        return estimates
    }
}
