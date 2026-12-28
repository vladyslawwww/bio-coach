import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    static func buildRecoveryReport(
        range: AnalyticsTimeRange,
        input: Input
    ) -> HistoricalAnalyticsLensReport {
        let cutoff = range.cutoffDate(from: input.referenceDate, calendar: input.calendar)
        let days = input.healthSnapshots
            .filter { isInWindow($0.day, cutoff: cutoff, input: input) }
            .sorted { $0.day < $1.day }
        let sampled = downsample(days, maxCount: 10)
        let series = days.map { snap in
            AnalyticsSeriesPoint(
                id: snap.id,
                date: snap.day,
                label: shortDateLabel(snap.day, calendar: input.calendar),
                primaryValue: snap.sleep?.durationHours ?? 0,
                secondaryValue: snap.heart?.hrvMilliseconds
            )
        }
        return HistoricalAnalyticsLensReport(
            lens: .recovery,
            range: range,
            sceneTitle: "Recovery & Readiness Landscape",
            sceneSubtitle: "5 Biometric Channels x Timeline",
            xAxisLabel: "Date",
            yAxisLabel: "Score",
            zAxisLabel: "Channel",
            rowLabels: ["Sleep", "HRV", "Steps", "Mood", "Energy"],
            columnLabels: sampled.map { shortDateLabel($0.day, calendar: input.calendar) },
            bars: sampled.enumerated().flatMap { recoveryBars(for: $1, colIdx: $0) },
            scatterPoints: buildRecoveryScatter(days: sampled, input: input),
            kpis: buildRecoveryKPIs(days: days),
            trendSeries: series,
            primarySeriesName: "Sleep (h)",
            secondarySeriesName: "HRV (ms)",
            summaryInsight: recoveryInsight(days: days, range: range)
        )
    }

    private static func recoveryBars(for snap: DailyHealthSnapshot, colIdx: Int) -> [SurfaceBarPoint] {
        biometricBars(for: snap, colIdx: colIdx) + subjectiveBars(for: snap, colIdx: colIdx)
    }

    private static func biometricBars(for snap: DailyHealthSnapshot, colIdx: Int) -> [SurfaceBarPoint] {
        var bars: [SurfaceBarPoint] = []
        if let sleep = snap.sleep {
            bars.append(makeSurfaceBar(
                id: "sleep-\(snap.id)",
                row: (0, "Sleep"),
                col: (colIdx, snap.id),
                value: min(sleep.durationHours / 9.0, 1.0),
                meta: (String(format: "%.1f h sleep", sleep.durationHours), "readiness")
            ))
        }
        if let hrv = snap.heart?.hrvMilliseconds ?? snap.sleep?.hrvMilliseconds {
            bars.append(makeSurfaceBar(
                id: "hrv-\(snap.id)",
                row: (1, "HRV"),
                col: (colIdx, snap.id),
                value: min(hrv / 100.0, 1.0),
                meta: (String(format: "%.0f ms", hrv), "longevity")
            ))
        }
        if let steps = snap.measuredSteps {
            bars.append(makeSurfaceBar(
                id: "steps-\(snap.id)",
                row: (2, "Steps"),
                col: (colIdx, snap.id),
                value: min(Double(steps) / 12000.0, 1.0),
                meta: ("\(steps.formatted()) steps", "longevity")
            ))
        }
        return bars
    }

    private static func subjectiveBars(for snap: DailyHealthSnapshot, colIdx: Int) -> [SurfaceBarPoint] {
        guard let mood = snap.mood else { return [] }
        let moodNorm = Double(mood.moodScore) / 5.0
        let energyNorm = Double(mood.energyScore) / 5.0
        return [
            SurfaceBarPoint(
                id: "mood-\(snap.id)",
                rowIndex: 3,
                columnIndex: colIdx,
                rowLabel: "Mood",
                columnLabel: snap.id,
                normalizedHeight: moodNorm,
                intensity: moodNorm,
                headline: "Mood · \(snap.id)",
                detail: "Mood \(mood.moodScore)/5 · Stress \(mood.stressScore)/5",
                pillarTag: "readiness"
            ),
            SurfaceBarPoint(
                id: "energy-\(snap.id)",
                rowIndex: 4,
                columnIndex: colIdx,
                rowLabel: "Energy",
                columnLabel: snap.id,
                normalizedHeight: energyNorm,
                intensity: energyNorm,
                headline: "Energy · \(snap.id)",
                detail: "Energy \(mood.energyScore)/5",
                pillarTag: "consistency"
            ),
        ]
    }
}
