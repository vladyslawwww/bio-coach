import BioCoachDomain
import Foundation

struct ObservedComparison {
    struct Sample {
        let isExposed: Bool
        let outcome: Double
    }

    let id: String
    let trigger: String
    let nudge: String
    let minimumDifference: Double

    func finding(
        samples: [Sample],
        minimumPairs: Int,
        describe: (Double) -> String
    ) -> CorrelationFinding? {
        let observations = samples.filter(\.outcome.isFinite)
        let exposed = observations.filter(\.isExposed).map(\.outcome)
        let reference = observations.filter { !$0.isExposed }.map(\.outcome)
        guard observations.count >= minimumPairs, exposed.count >= 2, reference.count >= 2 else {
            return nil
        }
        let difference = exposed.reduce(0, +) / Double(exposed.count)
            - reference.reduce(0, +) / Double(reference.count)
        guard difference.isFinite, abs(difference) >= minimumDifference else { return nil }
        return CorrelationFinding(
            id: id,
            triggerSummary: trigger,
            outcomeSummary: describe(difference),
            effectDelta: difference,
            sampleSize: observations.count,
            actionableNudge: nudge
        )
    }

    static func changeDescription(_ value: Double) -> String {
        let magnitude = String(format: "%.1f", abs(value))
        return "\(magnitude) \(value < 0 ? "lower" : "higher")"
    }
}
