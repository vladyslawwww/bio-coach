public import BioCoachDomain
public import Foundation

public extension HistoricalAnalytics3DEngine {
    /// Computes BMI per weigh-in using the most recent height recorded by that weigh-in.
    static func bodyMassIndexTrend(
        measurements: MeasurementCheckInSnapshot,
        calendar: Calendar = .current
    ) -> [AnalyticsSeriesPoint] {
        let heights = measurements.selectedTrend(for: .height).sorted(by: chronologicalReadingOrder)
        let weights = measurements.selectedTrend(for: .weight).sorted(by: chronologicalReadingOrder)
        var heightIndex = 0
        var latestHeight: Double?
        var points: [AnalyticsSeriesPoint] = []
        for weight in weights {
            while heightIndex < heights.count, heights[heightIndex].recordedAt <= weight.recordedAt {
                let height = heights[heightIndex].value
                if BodyMeasurementKind.height.accepts(height) {
                    latestHeight = height / 100
                }
                heightIndex += 1
            }
            guard let metres = latestHeight else { continue }
            let bmi = weight.value / (metres * metres)
            guard bmi.isFinite, bmi > 0 else { continue }
            points.append(AnalyticsSeriesPoint(
                id: "bmi-\(weight.id.uuidString)",
                date: weight.recordedAt,
                label: shortDateLabel(weight.recordedAt, calendar: calendar),
                primaryValue: bmi
            ))
        }
        return points
    }

    private static func chronologicalReadingOrder(
        _ lhs: BodyMeasurementReading,
        _ rhs: BodyMeasurementReading
    ) -> Bool {
        (lhs.recordedAt, lhs.id.uuidString) < (rhs.recordedAt, rhs.id.uuidString)
    }
}
