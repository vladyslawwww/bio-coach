import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    static func buildBodyReport(
        range: AnalyticsTimeRange,
        input: Input
    ) -> HistoricalAnalyticsLensReport {
        let cutoff = range.cutoffDate(from: input.referenceDate, calendar: input.calendar)
        let weights = input.measurements.dailyWeighIns(through: input.referenceDate, calendar: input.calendar)
        let fullTrend = computeWeightTrend(readings: weights)
        let filteredTrend = fullTrend.filter { isInWindow($0.date, cutoff: cutoff, input: input) }
        let measures = bodyTimelineSeries(cutoff: cutoff, input: input)
        let allDates = filteredTrend.map(\.date) + measures.flatMap { $0.points.map(\.date) }
        let days = Set(allDates.map { input.calendar.startOfDay(for: $0) }).sorted()
        let sampledDays = downsample(days, maxCount: 10)
        let bars = buildBodyBars(BodyBarsInput(
            timelineDays: sampledDays,
            weights: filteredTrend,
            measures: measures,
            calendar: input.calendar
        ))
        return HistoricalAnalyticsLensReport(
            lens: .body,
            range: range,
            sceneTitle: "Body Composition & Trend Trajectory",
            sceneSubtitle: "Body Composition and Measurements",
            xAxisLabel: "Check-In",
            yAxisLabel: "Relative Level",
            zAxisLabel: "Biometric",
            rowLabels: ["Scale Weight", "Trend Weight"] + measures.map(\.label),
            columnLabels: sampledDays.map { shortDateLabel($0, calendar: input.calendar) },
            bars: bars,
            scatterPoints: [],
            kpis: buildBodyKPIs(weights: filteredTrend, measures: measures),
            trendSeries: buildBodySeries(filteredTrend, calendar: input.calendar),
            primarySeriesName: "Scale (kg)",
            secondarySeriesName: "Trend (kg)",
            summaryInsight: bodyInsight(weights: filteredTrend, range: range)
        )
    }

    private static func buildBodySeries(
        _ points: [WeightTrendPoint],
        calendar: Calendar
    ) -> [AnalyticsSeriesPoint] {
        points.map {
            AnalyticsSeriesPoint(
                id: $0.id,
                date: $0.date,
                label: shortDateLabel($0.date, calendar: calendar),
                primaryValue: $0.scaleWeightKg,
                secondaryValue: $0.trendWeightKg
            )
        }
    }

    private static func buildBodyKPIs(
        weights: [WeightTrendPoint],
        measures: [BodyTimelineSeries]
    ) -> [AnalyticsKPI] {
        let latest = weights.last
        let rateLabel = weeklyDeltaKg(weights: weights).map { String(format: "%+.2f kg/wk", $0) }
            ?? "Need 2+ weigh-ins"
        let composition = measures.prefix(3).map { series in
            AnalyticsKPI(
                id: "body-\(series.label)",
                title: series.label == "Body Fat %" ? "Body Fat" : series.label,
                value: series.points.last.map { series.formatted($0.primaryValue) } ?? "No data",
                pillarTag: "physique"
            )
        }
        return [
            AnalyticsKPI(
                id: "body-scale",
                title: "Scale",
                value: latest.map { String(format: "%.1f kg", $0.scaleWeightKg) } ?? "No data",
                pillarTag: "strength",
                numericValue: latest?.scaleWeightKg,
                unit: "kg"
            ),
            AnalyticsKPI(
                id: "body-trend",
                title: "Trend",
                value: latest.map { String(format: "%.1f kg", $0.trendWeightKg) } ?? "No data",
                subtitle: rateLabel,
                pillarTag: "longevity",
                numericValue: latest?.trendWeightKg,
                unit: "kg"
            ),
        ] + composition
    }

    private static func weeklyDeltaKg(weights: [WeightTrendPoint]) -> Double? {
        guard let first = weights.first, let last = weights.last, weights.count >= 2 else { return nil }
        let days = last.date.timeIntervalSince(first.date) / 86400
        guard days >= 1 else { return nil }
        return ((last.trendWeightKg - first.trendWeightKg) / days) * 7.0
    }

    private static func bodyInsight(weights: [WeightTrendPoint], range: AnalyticsTimeRange) -> String {
        guard let latest = weights.last else {
            return "Log weight, body fat, or waist measurements to track your smoothed trend."
        }
        if let rate = weeklyDeltaKg(weights: weights) {
            return String(
                format: "Trend weight is %.1f kg (%+.2f kg/week across %@).",
                latest.trendWeightKg,
                rate,
                range.shortLabel
            )
        }
        return String(
            format: "Latest weight %.1f kg. Add another weigh-in to compute weekly rate.",
            latest.scaleWeightKg
        )
    }
}
