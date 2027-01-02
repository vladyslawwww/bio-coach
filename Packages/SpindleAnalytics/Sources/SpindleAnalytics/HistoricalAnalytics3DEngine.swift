public import Foundation
public import SpindleDomain

/// Deterministic multi-domain 3D & 2D historical analytics engine.
public enum HistoricalAnalytics3DEngine {
    public struct Input: Equatable, Sendable {
        public let workouts: [WorkoutSession]
        public let healthSnapshots: [DailyHealthSnapshot]
        public let wellnessSnapshot: WellnessRoutineSnapshot
        public let measurements: MeasurementCheckInSnapshot
        public let cardio: [ConditioningSession]
        public let referenceDate: Date
        public let calendar: Calendar
        public let trainingMuscle: MuscleGroup?

        public init(
            workouts: [WorkoutSession],
            healthSnapshots: [DailyHealthSnapshot],
            wellnessSnapshot: WellnessRoutineSnapshot,
            measurements: MeasurementCheckInSnapshot,
            cardio: [ConditioningSession],
            referenceDate: Date,
            calendar: Calendar = .current,
            trainingMuscle: MuscleGroup? = nil
        ) {
            self.workouts = workouts
            self.healthSnapshots = healthSnapshots
            self.wellnessSnapshot = wellnessSnapshot
            self.measurements = measurements
            self.cardio = cardio
            self.referenceDate = referenceDate
            self.calendar = calendar
            self.trainingMuscle = trainingMuscle
        }
    }

    public static func buildReport(
        lens: AnalyticsLens,
        range: AnalyticsTimeRange,
        input: Input
    ) -> HistoricalAnalyticsLensReport {
        switch lens {
        case .training: buildTrainingReport(range: range, input: input)
        case .recovery: buildRecoveryReport(range: range, input: input)
        case .nutrition: buildNutritionReport(range: range, input: input)
        case .body: buildBodyReport(range: range, input: input)
        }
    }

    /// MacroFactor-style exponentially weighted moving average (EWMA) for smooth trend weight.
    public static func computeWeightTrend(
        readings: [BodyMeasurementReading],
        alpha: Double = 0.18
    ) -> [WeightTrendPoint] {
        let clampedAlpha = min(max(alpha, 0.05), 0.95)
        let sorted = readings.sorted {
            if $0.recordedAt != $1.recordedAt {
                return $0.recordedAt < $1.recordedAt
            }
            return $0.id.uuidString < $1.id.uuidString
        }
        var result: [WeightTrendPoint] = []
        var runningTrend: Double?
        var previousDate: Date?
        for reading in sorted {
            let nextTrend: Double
            if let previous = runningTrend, let previousDate {
                let elapsedDays = max(1, reading.recordedAt.timeIntervalSince(previousDate) / 86400)
                let elapsedAlpha = 1 - pow(1 - clampedAlpha, elapsedDays)
                nextTrend = previous + elapsedAlpha * (reading.value - previous)
            } else {
                nextTrend = reading.value
            }
            runningTrend = nextTrend
            previousDate = reading.recordedAt
            result.append(WeightTrendPoint(
                id: reading.id.uuidString,
                date: reading.recordedAt,
                scaleWeightKg: reading.value,
                trendWeightKg: nextTrend
            ))
        }
        return result
    }

    static func isInWindow(_ date: Date, cutoff: Date?, input: Input) -> Bool {
        let startOfToday = input.calendar.startOfDay(for: input.referenceDate)
        let upperExclusive = input.calendar.date(byAdding: .day, value: 1, to: startOfToday)
            ?? input.referenceDate.addingTimeInterval(86400)
        guard date < upperExclusive else { return false }
        return cutoff.map { date >= $0 } ?? true
    }

    static func makeSurfaceBar(
        id: String,
        row: (Int, String),
        col: (Int, String),
        value: Double,
        meta: (detail: String, pillar: String)
    ) -> SurfaceBarPoint {
        SurfaceBarPoint(
            id: id,
            rowIndex: row.0,
            columnIndex: col.0,
            rowLabel: row.1,
            normalizedHeight: value,
            intensity: value,
            headline: "\(row.1) · \(col.1)",
            detail: meta.detail,
            pillarTag: meta.pillar
        )
    }

    static func shortDateLabel(_ date: Date, calendar: Calendar) -> String {
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        return "\(month)/\(day)"
    }

    static func downsample<T>(_ items: [T], maxCount: Int) -> [T] {
        guard maxCount > 0, items.count > maxCount else { return items }
        if maxCount == 1 {
            return [items[items.count - 1]]
        }
        let stride = Double(items.count - 1) / Double(maxCount - 1)
        return (0 ..< maxCount).map { idx in
            let sourceIdx = min(items.count - 1, Int((Double(idx) * stride).rounded()))
            return items[sourceIdx]
        }
    }

    static func formatTonnes(_ kg: Double) -> String {
        if kg >= 1000 {
            return String(format: "%.1f t", kg / 1000)
        }
        return "\(Int(kg.rounded())) kg"
    }
}
