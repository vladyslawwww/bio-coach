import BioCoachDomain
import Foundation

extension HistoricalAnalytics3DEngine {
    static func buildRecoveryScatter(
        days: [DailyHealthSnapshot],
        input: Input
    ) -> [ScatterPoint3D] {
        let includedDayIDs = Set(days.map(\.id))
        var volumeByDay: [String: Double] = [:]
        for session in input.workouts {
            let dayID = DailyHealthSnapshot.dayIdentifier(for: session.startedAt, calendar: input.calendar)
            guard includedDayIDs.contains(dayID) else { continue }
            let vol = session.sets.filter { !$0.isWarmup }.reduce(0.0) { $0 + $1.loadKg * Double($1.reps) }
            volumeByDay[dayID, default: 0] += vol
        }
        let maxVol = max(1.0, volumeByDay.values.max() ?? 1.0)
        return days.compactMap { snap -> ScatterPoint3D? in
            guard
                let sleep = snap.sleep,
                let hrv = snap.heart?.hrvMilliseconds ?? sleep.hrvMilliseconds
            else { return nil }
            let dayVol = volumeByDay[snap.id] ?? 0
            return ScatterPoint3D(
                id: "rec-cloud-\(snap.id)",
                axisX: min(sleep.durationHours / 10.0, 1.0),
                axisY: min(hrv / 110.0, 1.0),
                axisZ: min(dayVol / maxVol, 1.0),
                headline: snap.id,
                detail: String(
                    format: "%.1f h sleep · %.0f ms HRV · %@",
                    sleep.durationHours,
                    hrv,
                    formatTonnes(dayVol)
                ),
                pillarTag: "readiness"
            )
        }
    }

    static func buildRecoveryKPIs(days: [DailyHealthSnapshot]) -> [AnalyticsKPI] {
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

    static func recoveryInsight(days: [DailyHealthSnapshot], range: AnalyticsTimeRange) -> String {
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
