import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    private struct MeasurementRowSpec {
        let rowIndex: Int
        let label: String
        let unit: String
        let pillarTag: String
    }

    static func buildBodyBars(
        weights: [WeightTrendPoint],
        bodyFat: [BodyMeasurementReading],
        waist: [BodyMeasurementReading],
        calendar: Calendar
    ) -> [SurfaceBarPoint] {
        var bars = buildWeightBars(weights: weights, calendar: calendar)
        bars += buildMeasurementRow(
            readings: bodyFat,
            spec: MeasurementRowSpec(rowIndex: 2, label: "Body Fat %", unit: "%", pillarTag: "physique"),
            calendar: calendar
        )
        bars += buildMeasurementRow(
            readings: waist,
            spec: MeasurementRowSpec(rowIndex: 3, label: "Waist", unit: "cm", pillarTag: "consistency"),
            calendar: calendar
        )
        return bars
    }

    private static func buildWeightBars(
        weights: [WeightTrendPoint],
        calendar: Calendar
    ) -> [SurfaceBarPoint] {
        let values = weights.flatMap { [$0.scaleWeightKg, $0.trendWeightKg] }
        let minW = (values.min() ?? 60) - 1.5
        let spanW = max(3.0, (values.max() ?? 80) - minW)
        return weights.enumerated().flatMap { idx, pt -> [SurfaceBarPoint] in
            let label = shortDateLabel(pt.date, calendar: calendar)
            return [
                SurfaceBarPoint(
                    id: "scale-\(pt.id)",
                    rowIndex: 0,
                    columnIndex: idx,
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
                    columnIndex: idx,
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
        readings: [BodyMeasurementReading],
        spec: MeasurementRowSpec,
        calendar: Calendar
    ) -> [SurfaceBarPoint] {
        guard !readings.isEmpty else { return [] }
        let minVal = (readings.map(\.value).min() ?? 0) - 1.0
        let span = max(2.0, (readings.map(\.value).max() ?? 1) - minVal)
        return readings.enumerated().map { idx, reading in
            let label = shortDateLabel(reading.recordedAt, calendar: calendar)
            return SurfaceBarPoint(
                id: "\(spec.label)-\(reading.id.uuidString)",
                rowIndex: spec.rowIndex,
                columnIndex: idx,
                rowLabel: spec.label,
                columnLabel: label,
                normalizedHeight: (reading.value - minVal) / span,
                intensity: 0.75,
                headline: "\(spec.label) · \(label)",
                detail: String(format: "%.1f %@", reading.value, spec.unit),
                pillarTag: spec.pillarTag
            )
        }
    }
}
