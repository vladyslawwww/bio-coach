import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import SwiftUI

@MainActor
final class CoachingTrialController: ObservableObject {
    @Published var trial: CoachingTrial?
    @Published var message: String?
    @Published var hasLoaded = false
    @Published var findings: [CorrelationFinding] = []
    @Published var goalConfiguration: LongTermGoalConfiguration?
    @Published var goalStrategyState: GoalStrategyState?

    let repository: any TrainingPlanRepositoryProtocol
    var isLoading = false

    init(repository: (any TrainingPlanRepositoryProtocol)? = nil) {
        if let repository {
            self.repository = repository
        } else if AppLaunchScenario.current() == .midweekPattern {
            self.repository = InMemoryTrainingPlanRepository()
        } else if AppLaunchScenario.current()?.isReleaseProof == true {
            self.repository = InMemoryTrainingPlanRepository()
        } else {
            self.repository = TrainingSessionStore.localPlanRepository
        }
    }

    var canStart: Bool {
        hasLoaded && trial?.status != .active
    }
}
