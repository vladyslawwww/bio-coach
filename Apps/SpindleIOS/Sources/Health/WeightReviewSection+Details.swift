import Charts
import SpindleAnalytics
import SwiftUI

extension WeightReviewSection {
    var selectedPeriods: [BodyWeightReview.Period] {
        monthly ? report.months : report.weeks
    }

    var periodChart: some View {
        let periods = selectedPeriods
        return Group {
            if periods.isEmpty {
                Text("Log weigh-ins or connect Apple Health to see your averages.")
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            averageWeightChart(periods)
        }
    }

    var periodRows: some View {
        let periods = selectedPeriods
        return Group {
            ForEach(Array(periods.suffix(6).reversed())) { period in
                VStack(alignment: .leading, spacing: 4) {
                    Text(period.start, format: .dateTime.month(.abbreviated).day())
                        .font(.subheadline.weight(.semibold))
                    Text(summary(period))
                        .font(.footnote)
                        .foregroundStyle(SpindlePalette.inkMuted)
                    let macros = macroSummary(period)
                    if !macros.isEmpty {
                        Text(macros).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
                    }
                }
            }
        }
    }

    private func averageWeightChart(_ periods: [BodyWeightReview.Period]) -> some View {
        let averages = periods.suffix(12).filter { $0.averageWeightKg != nil }
        return Group {
            if averages.count > 1 {
                let weights = averages.compactMap(\.averageWeightKg)
                let takeaway = ChartTakeaway.sentence(
                    values: weights,
                    unit: "kg",
                    noun: monthly ? "month" : "week"
                )
                if let takeaway {
                    Text(takeaway).font(.subheadline.weight(.medium))
                }
                Chart(averages) { period in
                    if let value = period.averageWeightKg {
                        LineMark(x: .value("Period", period.start), y: .value("Avg kg", value))
                            .symbol(.circle)
                            .foregroundStyle(SpindlePalette.ink)
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 140)
                .accessibilityChartDescriptor(SpindleChartDescriptor(
                    title: "Average weight by \(monthly ? "month" : "week")",
                    summary: takeaway,
                    horizontalTitle: monthly ? "Month" : "Week",
                    verticalTitle: "Average weight in kilograms",
                    points: averages.compactMap { period in
                        period.averageWeightKg.map { .init(date: period.start, value: $0) }
                    },
                    formatValue: { "\($0.formatted(.number.precision(.fractionLength(1)))) kg" }
                ))
            }
        }
    }

    private func macroSummary(_ period: BodyWeightReview.Period) -> String {
        [
            period.averageProteinGrams.map { String(format: "%.0f g protein", $0) },
            period.averageCarbohydratesGrams.map { String(format: "%.0f g carbs", $0) },
            period.averageFatGrams.map { String(format: "%.0f g fat", $0) },
        ].compactMap(\.self).joined(separator: " · ")
    }

    private func summary(_ period: BodyWeightReview.Period) -> String {
        [
            period.averageWeightKg.map { String(format: "%.1f kg avg · %d days", $0, period.weighInDays) },
            period.changeKg.map { String(format: "%+.2f kg", $0) },
            period.averageIntakeKcal.map { String(format: "%.0f kcal avg · %d days", $0, period.intakeDays) },
        ].compactMap(\.self).joined(separator: " · ")
    }
}
