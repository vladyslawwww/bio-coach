public import BioCoachDomain
import Foundation

/// Pure deterministic lagged correlation engine that surfaces actionable behavioral links.
public struct CausalityCorrelationEngine: Sendable {
    public let lateBedtimeThresholdHour24: Double
    public let minimumSamplePairs: Int

    public init(lateBedtimeThresholdHour24: Double = 23.0, minimumSamplePairs: Int = 6) {
        self.lateBedtimeThresholdHour24 = lateBedtimeThresholdHour24
        let safeMinimumSamplePairs: Int = switch minimumSamplePairs {
        case Int.min ... 2:
            2
        default:
            minimumSamplePairs
        }
        self.minimumSamplePairs = safeMinimumSamplePairs
    }

    /// Evaluates whether sleeping after `lateBedtimeThresholdHour24` correlates with next-day gym skips.
    public func analyzeLateBedtimeGymSkip(snapshots: [DailyHealthSnapshot]) -> CorrelationFinding? {
        let ordered = snapshots.sorted { $0.day < $1.day }
        guard ordered.count >= minimumSamplePairs + 1 else {
            return nil
        }

        var lateNextDaySkips = 0
        var lateTotal = 0
        var earlyNextDaySkips = 0
        var earlyTotal = 0

        for index in 0 ..< (ordered.count - 1) {
            guard let sleep = ordered[index].sleep else {
                continue
            }
            let nextDaySkippedGym = !ordered[index + 1].didTrain
            if sleep.bedtimeHour24 > lateBedtimeThresholdHour24 {
                lateTotal += 1
                if nextDaySkippedGym {
                    lateNextDaySkips += 1
                }
            } else {
                earlyTotal += 1
                if nextDaySkippedGym {
                    earlyNextDaySkips += 1
                }
            }
        }

        guard lateTotal >= 2, earlyTotal >= 2, lateTotal + earlyTotal >= minimumSamplePairs else {
            return nil
        }

        let lateSkipRate = Double(lateNextDaySkips) / Double(lateTotal)
        let earlySkipRate = Double(earlyNextDaySkips) / Double(earlyTotal)
        let delta = lateSkipRate - earlySkipRate

        guard delta >= 0.20 else {
            return nil
        }

        let pct = Int((delta * 100.0).rounded())
        return CorrelationFinding(
            id: "late-bedtime-gym-skip",
            triggerSummary: "Bedtime after \(Int(lateBedtimeThresholdHour24)):00",
            outcomeSummary: "Next-day gym skip rate increases by +\(pct) percentage points",
            effectDelta: delta,
            sampleSize: lateTotal + earlyTotal,
            actionableNudge: "Start wind-down alarm at 22:15 or plan a 15-min Minimum Viable Workout."
        )
    }
}
