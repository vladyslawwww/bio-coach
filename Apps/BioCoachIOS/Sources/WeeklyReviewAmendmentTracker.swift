import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

struct WeeklyReviewAmendmentTracker {
    var baselineSnapshots: [DailyHealthSnapshot]?
    var previousRecommendation = ""
    var releaseProofUpdatedReviewID = ""

    static func reviewID(for snapshots: [DailyHealthSnapshot], calendar: Calendar) -> String {
        guard let week = weekInterval(for: snapshots, calendar: calendar) else { return "" }
        return DailyHealthSnapshot.dayIdentifier(for: week.start, calendar: calendar)
    }

    static func weekInterval(
        for snapshots: [DailyHealthSnapshot],
        calendar: Calendar
    ) -> DateInterval? {
        let referenceDay = snapshots.map(\.day).max() ?? Date()
        return calendar.dateInterval(of: .weekOfYear, for: referenceDay)
    }

    mutating func syncBaseline(
        snapshots: [DailyHealthSnapshot],
        plans: [PlannedActivityBlock],
        calendar: Calendar = .current
    ) {
        guard baselineSnapshots == nil else { return }
        baselineSnapshots = snapshots
        previousRecommendation = Self.recommendation(for: snapshots, plans: plans, calendar: calendar)
    }

    @MainActor
    mutating func handleUpdatedSnapshots(
        _ updatedSnapshots: [DailyHealthSnapshot],
        plans: [PlannedActivityBlock],
        persistedUpdatedReviewID: inout String,
        calendar: Calendar = .current
    ) -> Bool {
        let week = Self.weekInterval(for: updatedSnapshots, calendar: calendar)
        let nextRecommendation = Self.recommendation(for: updatedSnapshots, plans: plans, calendar: calendar)
        let currentReviewID = Self.reviewID(for: updatedSnapshots, calendar: calendar)
        let amended = hasLateFitatuChange(updatedSnapshots, week: week, calendar: calendar)
        if amended {
            recordAmendment(
                reviewID: currentReviewID,
                previous: previousRecommendation,
                updated: nextRecommendation,
                persistedUpdatedReviewID: &persistedUpdatedReviewID
            )
        }
        previousRecommendation = nextRecommendation
        baselineSnapshots = updatedSnapshots
        return amended
    }

    func isAmended(reviewID: String, persistedUpdatedReviewID: String) -> Bool {
        guard !reviewID.isEmpty else { return false }
        let activeID = AppLaunchScenario.current()?.isReleaseProof == true
            ? releaseProofUpdatedReviewID
            : persistedUpdatedReviewID
        return activeID == reviewID
    }
}

private extension WeeklyReviewAmendmentTracker {
    static func recommendation(
        for snapshots: [DailyHealthSnapshot],
        plans: [PlannedActivityBlock],
        calendar: Calendar
    ) -> String {
        guard let week = weekInterval(for: snapshots, calendar: calendar) else {
            return OfflineDailyCoach().brief(scores: nil).oneNextAction
        }
        let weekSnapshots = snapshots.filter { week.contains($0.day) }
        guard !weekSnapshots.isEmpty else {
            return OfflineDailyCoach().brief(scores: nil).oneNextAction
        }
        let target = max(
            plans.filter {
                week.contains($0.startDate)
                    && ($0.activityKind == .gym || $0.activityKind == .minimumViableSession)
            }.count,
            1
        )
        let scores = PillarScoringEngine(targetWorkoutsPerWeek: target).score(window: weekSnapshots)
        return OfflineDailyCoach().brief(scores: scores).oneNextAction
    }

    func hasLateFitatuChange(
        _ updatedSnapshots: [DailyHealthSnapshot],
        week: DateInterval?,
        calendar: Calendar
    ) -> Bool {
        guard let baselineSnapshots, !baselineSnapshots.isEmpty else { return false }
        let todayStart = calendar.startOfDay(for: Date())
        return updatedSnapshots.contains { updated in
            updated.nutrition?.source == .fitatuImport
                && updated.day < todayStart
                && week?.contains(updated.day) == true
                && baselineSnapshots.first(where: { $0.id == updated.id })?.nutrition != updated.nutrition
        }
    }

    @MainActor
    mutating func recordAmendment(
        reviewID: String,
        previous: String,
        updated: String,
        persistedUpdatedReviewID: inout String
    ) {
        let isReleaseProof = AppLaunchScenario.current()?.isReleaseProof == true
        if !isAmended(reviewID: reviewID, persistedUpdatedReviewID: persistedUpdatedReviewID) {
            if isReleaseProof {
                releaseProofUpdatedReviewID = reviewID
            } else {
                persistedUpdatedReviewID = reviewID
            }
        }
        guard !isReleaseProof else { return }
        Task { @MainActor in
            _ = await RecoveryReminderNotificationController.shared.scheduleWeeklyReviewAmendment(
                reviewID: reviewID,
                previousRecommendation: previous,
                updatedRecommendation: updated
            )
        }
    }
}
