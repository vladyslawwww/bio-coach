import BioCoachCoach
import BioCoachDomain
import Foundation

extension CoachHarnessStore {
    func keepPartialRun(threadID: UUID) async {
        guard
            !isThinking, let thread = threads.first(where: { $0.id == threadID }),
            let run = pendingRun(in: thread)
        else { return }
        do {
            let actions = try agent.savedActions(in: run.checkpoint)
            let message = CoachChatMessage(
                role: .assistant,
                text: run.draft.isEmpty ? "This reply was interrupted." : run.draft,
                toolActions: actions,
                createdAt: Date()
            )
            let history = run.steering.reduce(thread) { $0.appending($1) }
            try await persistRunThread(history.appending(message).savingPendingTurn(nil))
            errorMessage = nil
        } catch {
            errorMessage = "Could not save the interrupted reply."
        }
    }

    func resumePendingRun(executor: BioCoachAppToolExecutor) async {
        guard
            !isThinking, let thread = activeThread, let run = pendingRun(in: thread),
            let user = thread.messages.last, user.role == .user,
            let route = BYOKPlatform(rawValue: run.platform)
        else { return }
        beginRun(threadID: thread.id, executor: executor)
        draftResponse = run.draft
        defer { endRun() }
        guard let apiKey = await readStoredKey(for: route) else {
            errorMessage = "Add your \(route.displayName) API key to resume this turn."
            return
        }
        errorMessage = nil
        let request = TurnRequest(
            config: BYOKHarnessConfig(platform: route, apiKey: apiKey),
            threadID: thread.id,
            priorHistory: Array(thread.messages.dropLast()),
            promptText: user.text,
            attachments: user.attachments,
            now: user.createdAt,
            availableGeminiModels: [],
            checkpoint: run.checkpoint
        )
        await executeResumableTurn(request, executor: executor)
    }
}
