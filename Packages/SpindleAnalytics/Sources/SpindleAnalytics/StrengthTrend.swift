import Foundation
import SpindleDomain

enum StrengthTrend {
    /// Change in estimated one-rep max since each exercise was last done, averaged over the day's exercises.
    static func changes(in sessions: [Int: [WorkoutSession]]) -> [Int: Double] {
        var previousEstimates: [String: Double] = [:]
        var changes: [Int: Double] = [:]
        for day in sessions.keys.sorted() {
            let estimates = strongestSets(in: sessions[day] ?? [])
            let relativeChanges = estimates.keys.sorted().compactMap { exercise -> Double? in
                guard let previous = previousEstimates[exercise], let estimate = estimates[exercise] else {
                    return nil
                }
                let change = (estimate - previous) / previous
                return change.isFinite ? change : nil
            }
            if !relativeChanges.isEmpty {
                changes[day] = relativeChanges.reduce(0, +) / Double(relativeChanges.count)
            }
            previousEstimates.merge(estimates) { _, latest in latest }
        }
        return changes
    }

    private static func strongestSets(in sessions: [WorkoutSession]) -> [String: Double] {
        var estimates: [String: Double] = [:]
        for set in sessions.flatMap(\.sets) {
            let estimate = set.estimatedOneRepMaxKg
            guard estimate.isFinite, estimate > 0 else { continue }
            let name = set.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            estimates[name] = max(estimates[name] ?? 0, estimate)
        }
        return estimates
    }
}
