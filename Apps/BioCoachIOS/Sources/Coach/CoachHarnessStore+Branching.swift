import BioCoachDomain
import Foundation

extension CoachHarnessStore {
    func forkConversation(at messageID: UUID, replay: Bool) async {
        guard
            let original = activeThread,
            let index = original.messages.firstIndex(where: { $0.id == messageID })
        else { return }
        let anchor = original.messages[index]
        let end = replay ? index : index + 1
        let history = original.messages.prefix(end).map { message in
            CoachChatMessage(
                role: message.role,
                text: message.text,
                toolActions: message.toolActions.map { action in
                    CoachToolActionRecord(
                        toolName: action.toolName,
                        title: action.title,
                        detail: action.detail,
                        isMutation: action.isMutation,
                        isUndone: action.isUndone
                    )
                },
                attachments: message.attachments,
                createdAt: message.createdAt,
                modelTranscript: message.modelTranscript
            )
        }
        let fork = CoachChatThread(title: "Branch of " + original.title, messages: history, createdAt: Date())
        do {
            try await persistRunThread(fork)
            activeThreadID = fork.id
            if replay {
                pendingPromptDraft = anchor.text
            }
        } catch {
            errorMessage = "Could not save the conversation branch."
        }
    }
}
