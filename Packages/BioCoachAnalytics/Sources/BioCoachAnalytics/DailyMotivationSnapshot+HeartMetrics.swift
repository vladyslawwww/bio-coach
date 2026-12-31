import BioCoachDomain
import Foundation

extension DailyMotivationSnapshot {
    static func hrvInsight(
        today: DailyHealthSnapshot?,
        recent7: [DailyHealthSnapshot]
    ) -> HealthMetricInsight {
        let hrv = today?.hrvMilliseconds
        let avg = average(recent7.compactMap(\.hrvMilliseconds))
        let delta = hrv.flatMap { current in avg.map { current - $0 } }
        let band = compareHigher(value: hrv, baseline: avg, fallbackOptimal: 45, fallbackSteady: 30)
        return HealthMetricInsight(
            id: "hrv",
            title: "Heart rate variability",
            valueText: hrv.map { String(format: "%.0f ms", $0) } ?? "No data",
            subtitle: avg.map { String(format: "Usually %.0f ms", $0) } ?? "Higher tends to mean rested",
            directionality: .higherIsBetter,
            band: band,
            deltaText: delta.map { String(format: "%+.0f ms", $0) },
            isPositiveTrend: delta.map { $0 >= 0 }
        )
    }

    static func restingHeartRateInsight(
        today: DailyHealthSnapshot?,
        recent7: [DailyHealthSnapshot]
    ) -> HealthMetricInsight {
        let rhr = today?.restingHeartRateBpm
        let avg = average(recent7.compactMap(\.restingHeartRateBpm))
        let delta = rhr.flatMap { current in avg.map { current - $0 } }
        let band: MetricHealthBand = if let rhr, let avg, avg > 0 {
            rhr <= avg + 2 ? .optimal : (rhr <= avg + 5 ? .steady : .needsFocus)
        } else if let rhr {
            rhr <= 62 ? .optimal : (rhr <= 72 ? .steady : .needsFocus)
        } else {
            .noData
        }
        return HealthMetricInsight(
            id: "rhr",
            title: "Resting heart rate",
            valueText: rhr.map { String(format: "%.0f bpm", $0) } ?? "No data",
            subtitle: avg.map { String(format: "Usually %.0f bpm", $0) } ?? "Lower tends to mean rested",
            directionality: .lowerIsBetter,
            band: band,
            deltaText: delta.map { String(format: "%+.0f bpm", $0) },
            isPositiveTrend: delta.map { $0 <= 0 }
        )
    }

    private static func compareHigher(
        value: Double?,
        baseline: Double?,
        fallbackOptimal: Double,
        fallbackSteady: Double
    ) -> MetricHealthBand {
        guard let value else { return .noData }
        if let baseline, baseline > 0 {
            return value >= baseline * 0.95 ? .optimal : (value >= baseline * 0.85 ? .steady : .needsFocus)
        }
        return value >= fallbackOptimal ? .optimal : (value >= fallbackSteady ? .steady : .needsFocus)
    }
}
