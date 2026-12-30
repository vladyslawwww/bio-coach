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
            store.draftResponse = "Reviewing your recent volume and recovery..."
            store.liveActivitySteps = [
                CoachLiveActivityStep(title: "Thinking", detail: nil, isCompleted: false),
            ]
        }
        return store
    }

    private static func coachThreads(for scenario: AppLaunchScenario) -> [CoachChatThread] {
        guard scenario == .coachPopulated || scenario == .coachResponding || scenario == .coachInterrupted
        else {
            return []
        }
        let now = Date()
        var thread = CoachChatThread(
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
        )
        if scenario == .coachInterrupted {
            thread = thread.appending(CoachChatMessage(
                role: .user,
                text: "Adjust Lower A for knee comfort",
                createdAt: now.addingTimeInterval(5)
            ))
            if let pending = sampleInterruptedRun() {
                thread = thread.savingPendingTurn(pending)
            }
        }
        return [thread]
    }

    private static func sampleInterruptedRun() -> Data? {
        do {
            let checkpoint = try BYOKHarnessAgent.emptyCheckpoint(
                platform: .gemini,
                model: "gemini-3.5-flash-lite"
            )
            let run = CoachHarnessStore.PendingRun(
                platform: BYOKPlatform.gemini.rawValue,
                checkpoint: checkpoint,
                draft: "Drafting a lower-impact Lower A variation..."
            )
            return try JSONEncoder().encode(run)
        } catch {
            return nil
        }
    }
}
