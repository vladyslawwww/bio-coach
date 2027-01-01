import Foundation
import SpindleDomain

extension DailyNumbers {
    static func recovery(
        today: DailyHealthSnapshot?,
        week: [DailyHealthSnapshot],
        goals: PillarGoalThresholds
    ) -> [DailyNumber] {
        [
            stepsInsight(today: today, week: week, goals: goals),
            sleepInsight(today: today, week: week, goals: goals),
            hrvInsight(today: today, week: week),
            restingHeartRateInsight(today: today, week: week),
            activeEnergyInsight(today: today, week: week),
        ]
    }

    private static func stepsInsight(
        today: DailyHealthSnapshot?,
        week: [DailyHealthSnapshot],
        goals: PillarGoalThresholds
    ) -> DailyNumber {
        let steps = today?.measuredSteps
        let avg = average(week.compactMap(\.measuredSteps).map(Double.init))
        let delta = percentDelta(current: steps.map(Double.init), baseline: avg)
        return DailyNumber(
            id: "steps",
            title: "Steps",
            value: steps.map { $0.formatted() } ?? "No data",
            context: avg
                .map { "Usually \(Int($0.rounded()).formatted())" } ??
                "Goal \(goals.dailyStepGoal.formatted()) or more",
            change: delta.map(formatPercent)
        )
    }

    private static func sleepInsight(
        today: DailyHealthSnapshot?,
        week: [DailyHealthSnapshot],
        goals: PillarGoalThresholds
    ) -> DailyNumber {
        let hours = today?.sleep?.durationHours
        let avg = average(week.compactMap { $0.sleep?.durationHours })
        let delta = hours.flatMap { current in avg.map { current - $0 } }
        let goal = goals.sleepHoursGoal.formatted()
        let sub = avg.map { String(format: "Usually %.1f h", $0) } ?? "Goal \(goal) h or more"
        return DailyNumber(
            id: "sleep",
            title: "Sleep",
            value: hours.map { String(format: "%.1f h", $0) } ?? "No data",
            context: sub,
            change: delta.map { String(format: "%+.1f h", $0) }
        )
    }

    private static func activeEnergyInsight(
        today: DailyHealthSnapshot?,
        week: [DailyHealthSnapshot]
    ) -> DailyNumber {
        let kcal = today?.measuredActiveEnergyKcal
        let avg = average(week.compactMap(\.measuredActiveEnergyKcal).map(Double.init))
        let delta = percentDelta(current: kcal.map(Double.init), baseline: avg)
        return DailyNumber(
            id: "activeEnergy",
            title: "Energy burned",
            value: kcal.map { "\($0) kcal" } ?? "No data",
            context: avg.map { "Usually \(Int($0.rounded())) kcal" } ?? "From moving, not resting",
            change: delta.map(formatPercent)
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
