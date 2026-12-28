public import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    static func buildTrainingReport(
        range: AnalyticsTimeRange,
        input: Input
    ) -> HistoricalAnalyticsLensReport {
        let muscle = input.trainingMuscle
        let scoped = trainingSlices(range: range, input: input)
        let daily = range == .week
        let rowAxis = muscle == nil ? "Muscle Groups" : "Exercises"
        let buckets = trainingBuckets(from: scoped, daily: daily, calendar: input.calendar) { set in
            if muscle != nil {
                return set.exerciseName
            }
            return primaryMuscle(of: set)?.displayName ?? "Unclassified"
        }
        let counts = buckets.reduce(into: [String: Int]()) { counts, bucket in
            for (row, sets) in bucket.setsByRow {
                counts[row, default: 0] += sets.count
            }
        }
        let rows = counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
        let visibleRows = Array(rows.prefix(7))
        let visibleBuckets = downsample(buckets, maxCount: 8)
        let series = buckets.map { bucket in
            AnalyticsSeriesPoint(
                id: bucket.id,
                date: bucket.startDate,
                label: bucket.label,
                primaryValue: bucket.totalVolumeKg,
                secondaryValue: Double(bucket.workingSetCount)
            )
        }
        return HistoricalAnalyticsLensReport(
            lens: .training,
            range: range,
            sceneTitle: muscle.map { "\($0.displayName) Training Terrain" } ?? "Training Volume Terrain",
            sceneSubtitle: "\(rowAxis) × \(daily ? "Days" : "Weeks") × Working Sets",
            xAxisLabel: daily ? "Day" : "Week",
            yAxisLabel: "Working Sets",
            zAxisLabel: muscle == nil ? "Muscle" : "Exercise",
            rowLabels: visibleRows,
            columnLabels: visibleBuckets.map(\.label),
            bars: buildTrainingBars(buckets: visibleBuckets, rows: visibleRows),
            scatterPoints: buildTrainingScatter(sessions: scoped),
            kpis: buildTrainingKPIs(sessions: scoped),
            trendSeries: series,
            primarySeriesName: "Volume (kg)",
            secondarySeriesName: "Working Sets",
            summaryInsight: trainingInsight(sessions: scoped, leadingRow: rows.first, range: range)
        )
    }

    public static func trainingSlices(
        range: AnalyticsTimeRange,
        input: Input,
        muscle: MuscleGroup? = nil
    ) -> [TrainingSlice] {
        let selectedMuscle = muscle ?? input.trainingMuscle
        let cutoff = range.cutoffDate(from: input.referenceDate, calendar: input.calendar)
        let sessions = input.workouts
            .filter { isInWindow($0.startedAt, cutoff: cutoff, input: input) }
            .sorted { $0.startedAt < $1.startedAt }
        return sessions.compactMap { session -> TrainingSlice? in
            let sets = session.sets.filter { set in
                !set
                    .isWarmup &&
                    (selectedMuscle == nil || primaryMuscle(of: set) == selectedMuscle)
            }
            return sets.isEmpty ? nil : TrainingSlice(date: session.startedAt, sets: sets)
        }
    }

    private struct TrainingBucket {
        let id: String
        let startDate: Date
        let label: String
        let setsByRow: [String: [ExerciseSetLog]]
        let totalVolumeKg: Double
        let workingSetCount: Int
    }

    private static func trainingBuckets(
        from sessions: [TrainingSlice],
        daily: Bool,
        calendar: Calendar,
        row: (ExerciseSetLog) -> String
    ) -> [TrainingBucket] {
        var grouped: [Date: [ExerciseSetLog]] = [:]
        for session in sessions {
            let bucketDate = bucketStart(for: session.date, daily: daily, calendar: calendar)
            grouped[bucketDate, default: []].append(contentsOf: session.sets)
        }
        return grouped.keys.sorted().map { date in
            let sets = grouped[date] ?? []
            let byRow = Dictionary(grouping: sets, by: row)
            let volume = sets.reduce(0.0) { $0 + $1.loadKg * Double($1.reps) }
            return TrainingBucket(
                id: "train-\(Int(date.timeIntervalSince1970))",
                startDate: date,
                label: shortDateLabel(date, calendar: calendar),
                setsByRow: byRow,
                totalVolumeKg: volume,
                workingSetCount: sets.count
            )
        }
    }

    private static func bucketStart(for date: Date, daily: Bool, calendar: Calendar) -> Date {
        if daily {
            return calendar.startOfDay(for: date)
        }
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return calendar.date(from: components) ?? calendar.startOfDay(for: date)
    }

    private static func buildTrainingBars(
        buckets: [TrainingBucket],
        rows: [String]
    ) -> [SurfaceBarPoint] {
        let maxSets = max(
            1,
            buckets.flatMap { bucket in rows.map { bucket.setsByRow[$0]?.count ?? 0 } }.max() ?? 1
        )
        return rows.enumerated().flatMap { rowIdx, row in
            buckets.enumerated().compactMap { colIdx, bucket -> SurfaceBarPoint? in
                let sets = bucket.setsByRow[row] ?? []
                guard !sets.isEmpty else { return nil }
                let avgRIR = Double(sets.map(\.rir).reduce(0, +)) / Double(sets.count)
                let volume = sets.reduce(0.0) { $0 + $1.loadKg * Double($1.reps) }
                return SurfaceBarPoint(
                    id: "\(row)-\(bucket.id)",
                    rowIndex: rowIdx,
                    columnIndex: colIdx,
                    rowLabel: row,
                    columnLabel: bucket.label,
                    normalizedHeight: Double(sets.count) / Double(maxSets),
                    intensity: min(max(1.0 - (avgRIR / 5.0), 0.2), 1.0),
                    headline: "\(row) · \(bucket.label)",
                    detail: String(
                        format: "%d %@ · %@ · avg RIR %.1f",
                        sets.count,
                        sets.count == 1 ? "set" : "sets",
                        formatTonnes(volume),
                        avgRIR
                    ),
                    pillarTag: "strength"
                )
            }
        }
    }

    private static func trainingInsight(
        sessions: [TrainingSlice],
        leadingRow: String?,
        range: AnalyticsTimeRange
    ) -> String {
        let workingCount = sessions.reduce(0) { $0 + $1.sets.count }
        guard workingCount > 0 else {
            return "No working sets match this muscle and time range."
        }
        let lead = leadingRow ?? "Training"
        let summary = "\(workingCount) sets across \(sessions.count) sessions (\(range.shortLabel))"
        return "\(summary). Top: \(lead)."
    }
}
