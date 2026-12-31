import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func bodyDataQualityFlags(_ snapshot: MeasurementCheckInSnapshot) -> [String] {
        let calendar = health.calendar
        let now = health.now()
        let weights = snapshot.dailyWeighIns(through: now, calendar: calendar).suffix(2)
        var flags: [String] = []
        if let prior = weights.first, let latest = weights.last, prior.id != latest.id {
            let days = calendar.dateComponents(
                [.day],
                from: calendar.startOfDay(for: prior.recordedAt),
                to: calendar.startOfDay(for: latest.recordedAt)
            ).day
            if days == 1, abs(latest.value - prior.value) > 5 {
                flags.append("Weight changed more than 5 kg between adjacent local days. Check the entries.")
            }
        }
        let waist = snapshot.selectedTrend(for: .waist).last
        let hip = snapshot.selectedTrend(for: .hip).last
        if let waist, let hip, waist.value - hip.value > 15 {
            flags
                .append(
                    "Latest waist and hip differ substantially. Check their units and recording methods."
                )
        }
        return flags
    }
}
