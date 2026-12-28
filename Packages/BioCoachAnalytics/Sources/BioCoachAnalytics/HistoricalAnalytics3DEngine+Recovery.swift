import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    static func buildRecoveryReport(
        range: AnalyticsTimeRange,
        input: Input
    ) -> HistoricalAnalyticsLensReport {
        let cutoff = range.cutoffDate(from: input.referenceDate, calendar: input.calendar)
        let days = input.healthSnapshots
            .filter { isOnOrAfter($0.day, cutoff: cutoff) }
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
            scatterPoints: buildRecoveryScatter(days: sampled),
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

    private static func buildRecoveryScatter(days: [DailyHealthSnapshot]) -> [ScatterPoint3D] {
        days.compactMap { snap -> ScatterPoint3D? in
            guard let sleep = snap.sleep else { return nil }
            let hrv = snap.heart?.hrvMilliseconds ?? sleep.hrvMilliseconds ?? 55
            return ScatterPoint3D(
                id: "rec-cloud-\(snap.id)",
                axisX: min(sleep.durationHours / 10.0, 1.0),
                axisY: min(hrv / 110.0, 1.0),
                axisZ: Double(snap.mood?.energyScore ?? 3) / 5.0,
                headline: snap.id,
                detail: String(format: "%.1f h sleep · %.0f ms HRV", sleep.durationHours, hrv),
                pillarTag: "readiness"
            )
        }
    }

    private static func buildRecoveryKPIs(days: [DailyHealthSnapshot]) -> [AnalyticsKPI] {
        let sleeps = days.compactMap { $0.sleep?.durationHours }
        let hrvs = days.compactMap { $0.heart?.hrvMilliseconds ?? $0.sleep?.hrvMilliseconds }
        let steps = days.compactMap(\.measuredSteps)
        return [
            AnalyticsKPI(
                id: "rec-sleep",
                title: "Avg Sleep",
                value: sleeps.isEmpty ? "No data" : String(
                    format: "%.1f h",
                    sleeps.reduce(0, +) / Double(sleeps.count)
                ),
                pillarTag: "readiness"
            ),
            AnalyticsKPI(
                id: "rec-hrv",
                title: "Avg HRV",
                value: hrvs.isEmpty ? "No data" : String(
                    format: "%.0f ms",
                    hrvs.reduce(0, +) / Double(hrvs.count)
                ),
                pillarTag: "longevity"
            ),
            AnalyticsKPI(
                id: "rec-steps",
                title: "Avg Steps",
                value: steps.isEmpty ? "No data" : (steps.reduce(0, +) / steps.count).formatted(),
                pillarTag: "consistency"
            ),
        ]
    }

    private static func recoveryInsight(days: [DailyHealthSnapshot], range: AnalyticsTimeRange) -> String {
        let sleeps = days.compactMap { $0.sleep?.durationHours }
        guard !sleeps.isEmpty else {
            return "Sync Apple Health or log daily check-ins to map your 3D recovery terrain."
        }
        let avg = sleeps.reduce(0, +) / Double(sleeps.count)
        return String(
            format: "Averaging %.1f h sleep across %d days (%@).",
            avg,
            days.count,
            range.shortLabel
        )
    }
}
