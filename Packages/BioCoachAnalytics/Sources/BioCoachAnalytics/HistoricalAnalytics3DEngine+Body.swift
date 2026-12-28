import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    static func buildBodyReport(
        range: AnalyticsTimeRange,
        input: Input
    ) -> HistoricalAnalyticsLensReport {
        let cutoff = range.cutoffDate(from: input.referenceDate, calendar: input.calendar)
        let fullTrend = computeWeightTrend(readings: input.measurements.selectedTrend(for: .weight))
        let filteredTrend = fullTrend.filter { isInWindow($0.date, cutoff: cutoff, input: input) }
        let bodyFat = input.measurements.selectedTrend(for: .bodyFatPercent)
            .filter { isInWindow($0.recordedAt, cutoff: cutoff, input: input) }
        let waist = input.measurements.selectedTrend(for: .waist)
            .filter { isInWindow($0.recordedAt, cutoff: cutoff, input: input) }
        let hip = input.measurements.selectedTrend(for: .hip)
            .filter { isInWindow($0.recordedAt, cutoff: cutoff, input: input) }

        let sampledWeight = downsample(filteredTrend, maxCount: 10)
        let bars = buildBodyBars(BodyBarsInput(
            weights: sampledWeight,
            bodyFat: downsample(bodyFat, maxCount: 10),
            waist: downsample(waist, maxCount: 10),
            hip: downsample(hip, maxCount: 10),
            calendar: input.calendar
        ))
        let series = filteredTrend.map {
            AnalyticsSeriesPoint(
                id: $0.id,
                date: $0.date,
                label: shortDateLabel($0.date, calendar: input.calendar),
                primaryValue: $0.scaleWeightKg,
                secondaryValue: $0.trendWeightKg
            )
        }
        return HistoricalAnalyticsLensReport(
            lens: .body,
            range: range,
            sceneTitle: "Body Composition & Trend Trajectory",
            sceneSubtitle: "Scale Weight, EWMA Trend, Body Fat, Waist & Hip",
            xAxisLabel: "Check-In",
            yAxisLabel: "Relative Level",
            zAxisLabel: "Biometric",
            rowLabels: ["Scale Weight", "Trend Weight", "Body Fat %", "Waist", "Hip"],
            columnLabels: sampledWeight.map { shortDateLabel($0.date, calendar: input.calendar) },
            bars: bars,
            scatterPoints: [],
            kpis: buildBodyKPIs(weights: filteredTrend, bodyFat: bodyFat, waist: waist),
            trendSeries: series,
            primarySeriesName: "Scale (kg)",
            secondarySeriesName: "Trend (kg)",
            summaryInsight: bodyInsight(weights: filteredTrend, range: range)
        )
    }

    private static func buildBodyKPIs(
        weights: [WeightTrendPoint],
        bodyFat: [BodyMeasurementReading],
        waist: [BodyMeasurementReading]
    ) -> [AnalyticsKPI] {
        let latest = weights.last
        let rateLabel = weeklyDeltaKg(weights: weights).map { String(format: "%+.2f kg/wk", $0) }
            ?? "Need 2+ weigh-ins"
        let thirdTitle = bodyFat.last != nil ? "Body Fat" : "Waist"
        let thirdValue = bodyFat.last.map { String(format: "%.1f%%", $0.value) }
            ?? waist.last.map { String(format: "%.1f cm", $0.value) }
            ?? "No data"
        return [
            AnalyticsKPI(
                id: "body-scale",
                title: "Scale",
                value: latest.map { String(format: "%.1f kg", $0.scaleWeightKg) } ?? "No data",
                pillarTag: "strength"
            ),
            AnalyticsKPI(
                id: "body-trend",
                title: "Trend",
                value: latest.map { String(format: "%.1f kg", $0.trendWeightKg) } ?? "No data",
                subtitle: rateLabel,
                pillarTag: "longevity"
            ),
            AnalyticsKPI(id: "body-comp", title: thirdTitle, value: thirdValue, pillarTag: "physique"),
        ]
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
