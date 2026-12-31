import BioCoachDomain
import Foundation

extension DailyMotivationSnapshot {
    static func buildRecoveryMetrics(
        today: DailyHealthSnapshot?,
        recent7: [DailyHealthSnapshot]
    ) -> [HealthMetricInsight] {
        [
            stepsInsight(today: today, recent7: recent7),
            sleepInsight(today: today, recent7: recent7),
            hrvInsight(today: today, recent7: recent7),
            restingHeartRateInsight(today: today, recent7: recent7),
            activeEnergyInsight(today: today, recent7: recent7),
        ]
    }

    private static func stepsInsight(
        today: DailyHealthSnapshot?,
        recent7: [DailyHealthSnapshot]
    ) -> HealthMetricInsight {
        let steps = today?.measuredSteps
        let avg = average(recent7.compactMap(\.measuredSteps).map(Double.init))
        let delta = percentDelta(current: steps.map(Double.init), baseline: avg)
        let band: MetricHealthBand = switch steps {
        case nil: .noData
        case let value? where value >= 8000: .optimal
        case let value? where value >= 5000: .steady
        default: .needsFocus
        }
        return HealthMetricInsight(
            id: "steps",
            title: "Steps",
            valueText: steps.map { $0.formatted() } ?? "No data",
            subtitle: avg.map { "Usually \(Int($0.rounded()).formatted())" } ?? "Goal 8,000 or more",
            directionality: .higherIsBetter,
            band: band,
            deltaText: delta.map(formatPercent),
            isPositiveTrend: delta.map { $0 >= 0 }
        )
    }

    private static func sleepInsight(
        today: DailyHealthSnapshot?,
        recent7: [DailyHealthSnapshot]
    ) -> HealthMetricInsight {
        let hours = today?.sleep?.durationHours
        let avg = average(recent7.compactMap { $0.sleep?.durationHours })
        let delta = hours.flatMap { current in avg.map { current - $0 } }
        let band: MetricHealthBand = switch hours {
        case nil: .noData
        case let value? where value >= 7.5: .optimal
        case let value? where value >= 6.5: .steady
        default: .needsFocus
        }
        let sub = today?.hrvMilliseconds.map { String(format: "HRV %.0f ms", $0) }
            ?? avg.map { String(format: "Usually %.1f h", $0) } ?? "Goal 7.5 h or more"
        return HealthMetricInsight(
            id: "sleep",
            title: "Sleep",
            valueText: hours.map { String(format: "%.1f h", $0) } ?? "No data",
            subtitle: sub,
            directionality: .higherIsBetter,
            band: band,
            deltaText: delta.map { String(format: "%+.1f h", $0) },
            isPositiveTrend: delta.map { $0 >= 0 }
        )
    }

    private static func activeEnergyInsight(
        today: DailyHealthSnapshot?,
        recent7: [DailyHealthSnapshot]
    ) -> HealthMetricInsight {
        let kcal = today?.measuredActiveEnergyKcal
        let avg = average(recent7.compactMap(\.measuredActiveEnergyKcal).map(Double.init))
        let delta = percentDelta(current: kcal.map(Double.init), baseline: avg)
        let band: MetricHealthBand = switch kcal {
        case nil: .noData
        case let value? where value >= 450: .optimal
        case let value? where value >= 250: .steady
        default: .needsFocus
        }
        return HealthMetricInsight(
            id: "activeEnergy",
            title: "Energy burned",
            valueText: kcal.map { "\($0) kcal" } ?? "No data",
            subtitle: avg.map { "Usually \(Int($0.rounded())) kcal" } ?? "From moving, not resting",
            directionality: .higherIsBetter,
            band: band,
            deltaText: delta.map(formatPercent),
            isPositiveTrend: delta.map { $0 >= 0 }
        )
    }

    static func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    private static func percentDelta(current: Double?, baseline: Double?) -> Double? {
        guard let current, let baseline, baseline > 0 else { return nil }
        return ((current - baseline) / baseline) * 100.0
    }

    private static func formatPercent(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        guard rounded != 0 else { return "no change" }
        return rounded > 0 ? "up \(rounded)%" : "down \(-rounded)%"
    }
}
