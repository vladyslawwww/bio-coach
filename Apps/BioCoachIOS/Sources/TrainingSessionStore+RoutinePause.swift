import BioCoachPersistence
import Foundation

extension TrainingSessionStore {
    static func routinePauseCheck(for scenario: AppLaunchScenario) -> @Sendable (Date) async -> Bool {
        { date in
            guard !scenario.isReleaseProof else { return false }
            do {
                return try await WellnessRoutineRepository.local.snapshot().routinePause?
                    .isActive(at: date)
                    == true
            } catch {
                return false
            }
        }
    }

    func refreshRecommendation() async {
        await coordinator.refreshRecommendationForCurrentEvidence()
    }
}
