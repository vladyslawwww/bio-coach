import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import Foundation

extension MainTabsView {
    static func makeCoachStore(
        for scenario: AppLaunchScenario?,
        styleRepo: any TrainingStyleRepositoryProtocol
    ) -> CoachHarnessStore {
        guard let scenario else { return CoachHarnessStore(styleRepo: styleRepo) }
        let initial = coachThreads(for: scenario)
        let store = CoachHarnessStore(
            threadRepo: InMemoryCoachConversationRepository(initial: initial),
            memoryRepo: InMemoryCoachMemoryRepository(),
            styleRepo: styleRepo,
            secrets: KeychainSecretStore.shared
        )
        if scenario == .coachOffline {
            store.errorMessage = "Offline mode. Connect to chat with your BYOK provider."
        } else if scenario == .coachError {
            store.errorMessage = "API request failed. Check your API key in settings."
        } else if scenario == .coachResponding, let first = initial.first {
            store.activeThreadID = first.id
            store.activeTurnThreadID = first.id
            store.isThinking = true
            store.acceptsSteering = true
            store.draftResponse = streamingComponentReply
            store.liveActivitySteps = [
                CoachLiveActivityStep(title: "Thinking", detail: nil, isCompleted: false),
            ]
        }
        return store
    }
}
