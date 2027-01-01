import Foundation
import SpindleClew
import SpindleDomain
import SpindlePersistence

extension AppRootView {
    static func makeClewStore(
        for scenario: AppLaunchScenario?,
        styleRepo: any TrainingStyleRepositoryProtocol
    ) -> ClewHarnessStore {
        guard let scenario else { return ClewHarnessStore(styleRepo: styleRepo) }
        let initial = clewThreads(for: scenario)
        let store = ClewHarnessStore(
            threadRepo: InMemoryClewConversationRepository(initial: initial),
            memoryRepo: InMemoryClewMemoryRepository(),
            styleRepo: styleRepo,
            secrets: KeychainSecretStore.shared
        )
        if scenario == .clewOffline {
            store.errorMessage = "You are offline. Clew needs a connection to reply."
        } else if scenario == .clewError {
            store.errorMessage = "No reply came back. Check your API key in settings."
        } else if scenario == .clewResponding, let first = initial.first {
            store.activeThreadID = first.id
            store.activeTurnThreadID = first.id
            store.isThinking = true
            store.acceptsSteering = true
            store.draftResponse = streamingComponentReply
            store.liveActivitySteps = [
                ClewLiveActivityStep(title: "Thinking", detail: nil, isCompleted: false),
            ]
        }
        return store
    }
}
