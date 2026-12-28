import BioCoachAnalytics
import BioCoachDomain
import Foundation

extension WeeklyReviewSection {
    var referenceDay: Date {
        snapshots.map(\.day).max() ?? Date()
    }

    var week: DateInterval? {
        calendar.dateInterval(of: .weekOfYear, for: referenceDay)
    }

    var weekEndLabel: Date? {
        guard let week else { return nil }
        return calendar.date(byAdding: .second, value: -1, to: week.end)
    }

    var reviewID: String {
        String(Int(week?.start.timeIntervalSince1970 ?? 0))
    }

    var isAmended: Bool {
        let currentID = AppLaunchScenario.current()?.isReleaseProof == true
            ? releaseProofUpdatedReviewID
            : updatedReviewID
        return currentID == reviewID
    }

    var weekSnapshots: [DailyHealthSnapshot] {
        guard let week else { return [] }
        return snapshots.filter { week.contains($0.day) }
    }

    var previousSnapshots: [DailyHealthSnapshot] {
        guard let week, let previousStart = calendar.date(byAdding: .day, value: -7, to: week.start) else {
            return []
        }
        return snapshots.filter { $0.day >= previousStart && $0.day < week.start }
    }

    var thisWeekPlans: [PlannedActivityBlock] {
        guard let week else { return [] }
        return PlanAdherence.plansInForce(
            currentPlans: plans,
            changes: planChanges,
            through: weekEndLabel ?? week.end
        ).filter { week.contains($0.startDate) }
    }

    var previousWeekPlans: [PlannedActivityBlock] {
        guard
            let week,
            let previousStart = calendar.date(byAdding: .day, value: -7, to: week.start),
            let cutoff = calendar.date(byAdding: .second, value: -1, to: week.start)
        else { return [] }
        let previousWeek = DateInterval(start: previousStart, end: week.start)
        return PlanAdherence.plansInForce(
            currentPlans: plans,
            changes: planChanges,
            through: cutoff
        ).filter { previousWeek.contains($0.startDate) }
    }
}
