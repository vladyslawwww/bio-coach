import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    struct BodyBarsInput {
        let timelineDays: [Date]
        let weights: [WeightTrendPoint]
        let bodyFat: [BodyMeasurementReading]
        let waist: [BodyMeasurementReading]
        let hip: [BodyMeasurementReading]
        let calendar: Calendar
    }

    private struct MeasurementRowSpec {
        let rowIndex: Int
        let label: String
        let unit: String
        let pillarTag: String
    }

    static func unifiedBodyTimelineDays(
        weights: [WeightTrendPoint],
        bodyFat: [BodyMeasurementReading],
        waist: [BodyMeasurementReading],
        hip: [BodyMeasurementReading],
        calendar: Calendar
    ) -> [Date] {
        var uniqueByID: [String: Date] = [:]
        let allDates = weights.map(\.date)
            + bodyFat.map(\.recordedAt)
            + waist.map(\.recordedAt)
            + hip.map(\.recordedAt)
        for date in allDates {
            let dayStart = calendar.startOfDay(for: date)
            let dayID = DailyHealthSnapshot.dayIdentifier(for: dayStart, calendar: calendar)
            uniqueByID[dayID] = dayStart
        }
        return uniqueByID.values.sorted()
    }

    static func buildBodyBars(_ data: BodyBarsInput) -> [SurfaceBarPoint] {
        let columnByDayID = Dictionary(uniqueKeysWithValues: data.timelineDays.enumerated().map {
            (DailyHealthSnapshot.dayIdentifier(for: $0.element, calendar: data.calendar), $0.offset)
        })
        var bars = buildWeightBars(
            weights: data.weights,
            columnByDayID: columnByDayID,
            calendar: data.calendar
        )
        bars += buildMeasurementRow(
            readings: data.bodyFat,
            spec: MeasurementRowSpec(rowIndex: 2, label: "Body Fat %", unit: "%", pillarTag: "physique"),
            columnByDayID: columnByDayID,
            calendar: data.calendar
        )
        bars += buildMeasurementRow(
            readings: data.waist,
            spec: MeasurementRowSpec(rowIndex: 3, label: "Waist", unit: "cm", pillarTag: "consistency"),
            columnByDayID: columnByDayID,
            calendar: data.calendar
        )
        bars += buildMeasurementRow(
            readings: data.hip,
            spec: MeasurementRowSpec(rowIndex: 4, label: "Hip", unit: "cm", pillarTag: "readiness"),
            columnByDayID: columnByDayID,
            calendar: data.calendar
        )
        return bars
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
        readings: [BodyMeasurementReading],
        spec: MeasurementRowSpec,
        columnByDayID: [String: Int],
        calendar: Calendar
    ) -> [SurfaceBarPoint] {
        var latestByCol: [Int: BodyMeasurementReading] = [:]
        for reading in readings {
            let dayID = DailyHealthSnapshot.dayIdentifier(for: reading.recordedAt, calendar: calendar)
            if let col = columnByDayID[dayID] {
                latestByCol[col] = reading
            }
        }
        let aligned = latestByCol.sorted { $0.key < $1.key }
        guard !aligned.isEmpty else { return [] }
        let minVal = (aligned.map(\.value.value).min() ?? 0) - 1.0
        let span = max(2.0, (aligned.map(\.value.value).max() ?? 1) - minVal)
        return aligned.map { col, reading in
            let label = shortDateLabel(reading.recordedAt, calendar: calendar)
            return SurfaceBarPoint(
                id: "\(spec.label)-\(reading.id.uuidString)",
                rowIndex: spec.rowIndex,
                columnIndex: col,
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
