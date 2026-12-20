import BioCoachDomain
import Foundation

extension WeeklyReviewSection {
    func handleUpdatedReviewSnapshots(_ updatedSnapshots: [DailyHealthSnapshot]) {
        guard
            let baselineSnapshots,
            baselineSnapshots.isEmpty == false,
            updatedSnapshots.contains(where: { updated in
                guard
                    updated.nutrition?.source == .fitatuImport,
                    updated.day < calendar.startOfDay(for: Date()),
                    week?.contains(updated.day) == true
                else { return false }
                return baselineSnapshots.first(where: { $0.id == updated.id })?.nutrition != updated
                    .nutrition
            })
        else {
            previousRecommendation = action
            baselineSnapshots = updatedSnapshots
            return
        }
        let recommendation = action
        if isAmended == false {
            if AppLaunchScenario.current()?.isReleaseProof == true {
                releaseProofUpdatedReviewID = reviewID
            } else {
                updatedReviewID = reviewID
            }
        }
        if AppLaunchScenario.current()?.isReleaseProof != true {
            Task { @MainActor in
                _ = await RecoveryReminderNotificationController.shared.scheduleWeeklyReviewAmendment(
                    reviewID: reviewID,
                    previousRecommendation: previousRecommendation,
                    updatedRecommendation: recommendation
                )
            }
        }
        previousRecommendation = recommendation
        self.baselineSnapshots = updatedSnapshots
    }
}
