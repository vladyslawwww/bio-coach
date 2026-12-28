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
        let store = CoachHarnessStore(
            threadRepo: InMemoryCoachConversationRepository(initial: coachThreads(for: scenario)),
            memoryRepo: InMemoryCoachMemoryRepository(),
            styleRepo: styleRepo,
            secrets: KeychainSecretStore.shared
        )
        if scenario == .coachOffline {
            store.errorMessage = "Offline mode. Connect to chat with your BYOK provider."
        } else if scenario == .coachError {
            store.errorMessage = "API request failed. Check your API key in settings."
        }
        return store
    }

    private static func coachThreads(for scenario: AppLaunchScenario) -> [CoachChatThread] {
        guard scenario == .coachPopulated else { return [] }
        let now = Date()
        return [
            CoachChatThread(
                title: "Upper/Lower Split",
                messages: [
                    CoachChatMessage(
                        role: .user,
                        text: "Build me a 4-day Upper/Lower routine",
                        createdAt: now
                    ),
                    CoachChatMessage(
                        role: .assistant,
                        text: "Created Upper A and Lower A in your Routines tab. Ready to start anytime.",
                        toolActions: [
                            CoachToolActionRecord(
                                toolName: "save_routine",
                                title: "Saved routine Upper A",
                                detail: "5 exercises",
                                isMutation: true
                            ),
                        ],
                        createdAt: now.addingTimeInterval(2)
                    ),
                ],
                createdAt: now
            ),
        ]
    }
}
