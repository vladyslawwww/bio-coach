import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    struct BodyTimelineSeries {
        let label: String
        let unit: String
        let points: [AnalyticsSeriesPoint]

        func formatted(_ value: Double) -> String {
            let suffix = unit.isEmpty || unit == "%" ? unit : " \(unit)"
            return String(format: "%.1f", value) + suffix
        }
    }

    struct BodyBarsInput {
        let timelineDays: [Date]
        let weights: [WeightTrendPoint]
        let measures: [BodyTimelineSeries]
        let calendar: Calendar
    }

    static func bodyTimelineSeries(cutoff: Date?, input: Input) -> [BodyTimelineSeries] {
        let kinds = BodyMeasurementKind.allCases.filter { $0 != .weight }
        var series = kinds.map { kind in
            let readings = input.measurements.selectedTrend(for: kind)
                .filter { isInWindow($0.recordedAt, cutoff: cutoff, input: input) }
                .sorted { ($0.recordedAt, $0.id.uuidString) < ($1.recordedAt, $1.id.uuidString) }
            return BodyTimelineSeries(
                label: kind == .bodyFatPercent ? "Body Fat %" : kind.displayName,
                unit: kind.unit,
                points: readings.map { reading in
                    AnalyticsSeriesPoint(
                        id: reading.id.uuidString,
                        date: reading.recordedAt,
                        label: shortDateLabel(reading.recordedAt, calendar: input.calendar),
                        primaryValue: reading.value
                    )
                }
            )
        }
        let bmi = bodyMassIndexTrend(measurements: input.measurements, calendar: input.calendar)
            .filter { isInWindow($0.date, cutoff: cutoff, input: input) }
        series.insert(BodyTimelineSeries(label: "BMI", unit: "", points: bmi), at: 1)
        return series
    }

    static func buildBodyBars(_ data: BodyBarsInput) -> [SurfaceBarPoint] {
        let columnByDayID = Dictionary(uniqueKeysWithValues: data.timelineDays.enumerated().map {
            (DailyHealthSnapshot.dayIdentifier(for: $0.element, calendar: data.calendar), $0.offset)
        })
        let weights = buildWeightBars(
            weights: data.weights,
            columnByDayID: columnByDayID,
            calendar: data.calendar
        )
        return weights + data.measures.enumerated().flatMap { row, series in
            buildMeasurementRow(
                series,
                rowIndex: row + 2,
                columnByDayID: columnByDayID,
                calendar: data.calendar
            )
        }
    }

    private static func buildWeightBars(
        weights: [WeightTrendPoint],
        columnByDayID: [String: Int],
        calendar: Calendar
    ) -> [SurfaceBarPoint] {
        var latestByCol: [Int: WeightTrendPoint] = [:]
        for point in weights {
            let dayID = DailyHealthSnapshot.dayIdentifier(for: point.date, calendar: calendar)
            if let col = columnByDayID[dayID] {
                latestByCol[col] = point
            }
        }
        let aligned = latestByCol.sorted { $0.key < $1.key }
        guard !aligned.isEmpty else { return [] }
        let values = aligned.flatMap { [$0.value.scaleWeightKg, $0.value.trendWeightKg] }
        let minW = (values.min() ?? 60) - 1.5
        let spanW = max(3.0, (values.max() ?? 80) - minW)
        return aligned.flatMap { col, pt -> [SurfaceBarPoint] in
            let label = shortDateLabel(pt.date, calendar: calendar)
            return [
                SurfaceBarPoint(
                    id: "scale-\(pt.id)",
                    rowIndex: 0,
                    columnIndex: col,
                    rowLabel: "Scale Weight",
                    columnLabel: label,
                    normalizedHeight: (pt.scaleWeightKg - minW) / spanW,
                    intensity: 0.65,
                    headline: "Scale · \(label)",
                    detail: String(format: "%.1f kg", pt.scaleWeightKg),
                    pillarTag: "strength"
                ),
                SurfaceBarPoint(
                    id: "trend-\(pt.id)",
                    rowIndex: 1,
                    columnIndex: col,
                    rowLabel: "Trend Weight",
                    columnLabel: label,
                    normalizedHeight: (pt.trendWeightKg - minW) / spanW,
                    intensity: 0.9,
                    headline: "Trend · \(label)",
                    detail: String(format: "%.2f kg smoothed", pt.trendWeightKg),
                    pillarTag: "longevity"
                ),
            ]
        }
    }

    private static func buildMeasurementRow(
        _ series: BodyTimelineSeries,
        rowIndex: Int,
        columnByDayID: [String: Int],
        calendar: Calendar
    ) -> [SurfaceBarPoint] {
        var latestByCol: [Int: AnalyticsSeriesPoint] = [:]
        for point in series.points {
            let dayID = DailyHealthSnapshot.dayIdentifier(for: point.date, calendar: calendar)
            if let col = columnByDayID[dayID] {
                latestByCol[col] = point
            }
        }
        let aligned = latestByCol.sorted { $0.key < $1.key }
        guard !aligned.isEmpty else { return [] }
        let values = aligned.map(\.value.primaryValue)
        let minimum = (values.min() ?? 0) - 1
        let span = max(2, (values.max() ?? 1) - minimum)
        return aligned.map { col, point in
            SurfaceBarPoint(
                id: "\(series.label)-\(point.id)",
                rowIndex: rowIndex,
                columnIndex: col,
                rowLabel: series.label,
                columnLabel: point.label,
                normalizedHeight: (point.primaryValue - minimum) / span,
                intensity: 0.75,
                headline: "\(series.label) · \(point.label)",
                detail: series.formatted(point.primaryValue),
                pillarTag: "physique"
            )
        }
    }
}
