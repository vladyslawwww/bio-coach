import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    static func buildTrainingReport(
        range: AnalyticsTimeRange,
        input: Input
    ) -> HistoricalAnalyticsLensReport {
        let cutoff = range.cutoffDate(from: input.referenceDate, calendar: input.calendar)
        let filtered = input.workouts
            .filter { isInWindow($0.startedAt, cutoff: cutoff, input: input) }
            .sorted { $0.startedAt < $1.startedAt }

        let useDailyBuckets = range == .week
        let buckets = trainingBuckets(from: filtered, daily: useDailyBuckets, calendar: input.calendar)
        let muscles = topMuscleGroups(from: filtered, maxCount: 7)
        let bars = buildTrainingBars(buckets: buckets, muscles: muscles)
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
            sceneTitle: "Training Volume Terrain",
            sceneSubtitle: "Muscle Groups x \(useDailyBuckets ? "Days" : "Weeks") x Working Sets",
            xAxisLabel: useDailyBuckets ? "Day" : "Week",
            yAxisLabel: "Hard Sets",
            zAxisLabel: "Muscle",
            rowLabels: muscles.map(\.displayName),
            columnLabels: buckets.map(\.label),
            bars: bars,
            scatterPoints: buildTrainingScatter(sessions: filtered),
            kpis: buildTrainingKPIs(sessions: filtered),
            trendSeries: series,
            primarySeriesName: "Volume (kg)",
            secondarySeriesName: "Working Sets",
            summaryInsight: trainingInsight(sessions: filtered, muscles: muscles, range: range)
        )
    }

    private struct TrainingBucket {
        let id: String
        let startDate: Date
        let label: String
        let setsByMuscle: [MuscleGroup: [ExerciseSetLog]]
        let totalVolumeKg: Double
        let workingSetCount: Int
    }

    private static func trainingBuckets(
        from sessions: [WorkoutSession],
        daily: Bool,
        calendar: Calendar
    ) -> [TrainingBucket] {
        var grouped: [Date: [ExerciseSetLog]] = [:]
        for session in sessions {
            let bucketDate = bucketStart(for: session.startedAt, daily: daily, calendar: calendar)
            let working = session.sets.filter { !$0.isWarmup }
            guard !working.isEmpty else { continue }
            grouped[bucketDate, default: []].append(contentsOf: working)
        }
        return downsample(grouped.keys.sorted(), maxCount: 8).map { date in
            let sets = grouped[date] ?? []
            let byMuscle = Dictionary(grouping: sets) { resolvePrimaryMuscle(for: $0.exerciseName) }
            let volume = sets.reduce(0.0) { $0 + $1.loadKg * Double($1.reps) }
            return TrainingBucket(
                id: "train-\(Int(date.timeIntervalSince1970))",
                startDate: date,
                label: shortDateLabel(date, calendar: calendar),
                setsByMuscle: byMuscle,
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

    private static func topMuscleGroups(from sessions: [WorkoutSession], maxCount: Int) -> [MuscleGroup] {
        let working = sessions.flatMap { $0.sets.filter { !$0.isWarmup } }
        let grouped = Dictionary(grouping: working) { resolvePrimaryMuscle(for: $0.exerciseName) }
        return grouped
            .sorted { ($0.value.count, $1.key.displayName) > ($1.value.count, $0.key.displayName) }
            .prefix(maxCount)
            .map(\.key)
    }

    private static func buildTrainingBars(
        buckets: [TrainingBucket],
        muscles: [MuscleGroup]
    ) -> [SurfaceBarPoint] {
        let maxSets = max(
            1,
            buckets.flatMap { bucket in muscles.map { bucket.setsByMuscle[$0]?.count ?? 0 } }.max() ?? 1
        )
        return muscles.enumerated().flatMap { rowIdx, muscle in
            buckets.enumerated().compactMap { colIdx, bucket -> SurfaceBarPoint? in
                let sets = bucket.setsByMuscle[muscle] ?? []
                guard !sets.isEmpty else { return nil }
                let avgRIR = Double(sets.map(\.rir).reduce(0, +)) / Double(sets.count)
                let volume = sets.reduce(0.0) { $0 + $1.loadKg * Double($1.reps) }
                return SurfaceBarPoint(
                    id: "\(muscle.rawValue)-\(bucket.id)",
                    rowIndex: rowIdx,
                    columnIndex: colIdx,
                    rowLabel: muscle.displayName,
                    columnLabel: bucket.label,
                    normalizedHeight: Double(sets.count) / Double(maxSets),
                    intensity: min(max(1.0 - (avgRIR / 5.0), 0.2), 1.0),
                    headline: "\(muscle.displayName) · \(bucket.label)",
                    detail: String(
                        format: "%d sets · %@ · avg RIR %.1f",
                        sets.count,
                        formatTonnes(volume),
                        avgRIR
                    ),
                    pillarTag: "strength"
                )
            }
        }
    }

    private static func trainingInsight(
        sessions: [WorkoutSession],
        muscles: [MuscleGroup],
        range: AnalyticsTimeRange
    ) -> String {
        let workingCount = sessions.reduce(0) { $0 + $1.sets.filter { !$0.isWarmup }.count }
        guard workingCount > 0 else {
            return "Log sets on the Train tab to populate your 3D muscle-volume terrain."
        }
        let lead = muscles.first?.displayName ?? "Training"
        let summary = "\(workingCount) sets across \(sessions.count) sessions (\(range.shortLabel))"
        return "\(summary). Top: \(lead)."
    }
}
