import Foundation

extension TrainingSessionStore {
    func refreshRecommendation() async {
        await coordinator.refreshRecommendationForCurrentEvidence()
    }
}
