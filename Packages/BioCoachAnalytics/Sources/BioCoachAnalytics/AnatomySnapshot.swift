public import BioCoachDomain
public import Foundation

/// Representative readings retain their original source, time and estimation method.
public struct AnatomySnapshot: Equatable, Sendable {
    public let readings: [BodyMeasurementReading]
    public let weeklyGoalKg: Double?

    public var illustrativeBodyFatContourMultiplier: Double? {
        guard let value = readings.first(where: { $0.kind == .bodyFatPercent })?.value else { return nil }
        return 1 + value / 250
    }

    public init(measurements: MeasurementCheckInSnapshot, goals: ProgressGoals, through date: Date) {
        readings = BodyMeasurementKind.allCases.compactMap { kind in
            measurements.selectedTrend(for: kind)
                .filter { $0.recordedAt <= date && kind.accepts($0.value) }
                .max { ($0.recordedAt, $0.id.uuidString) < ($1.recordedAt, $1.id.uuidString) }
        }
        if
            let weight = readings.first(where: { $0.kind == .weight })?.value,
            let change = goals.weightChangeKgPerWeek, goals.isValid, weight + change > 0
        {
            weeklyGoalKg = weight + change
        } else {
            weeklyGoalKg = nil
        }
    }
}
