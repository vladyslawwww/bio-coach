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
                createdAt: Date(),
                reasoningSummary: run.reasoningSummary
            )
            let (applied, unapplied) = splitSteering(for: thread)
            let history = applied.reduce(thread) { $0.appending($1) }
            try await persistRunThread(history.appending(message).savingPendingTurn(nil))
            restoreUnappliedSteering(unapplied)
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
        reasoningSummary = run.reasoningSummary ?? ""
        defer { endRun() }
        guard let apiKey = await readStoredKey(for: route) else {
            errorMessage = "Add your \(route.displayName) API key to resume this turn."
            return
        }
        errorMessage = nil
        let geminiModels: [String]
        if route == .gemini {
            let catalog = route == platform
                ? discoveredModels
                : BYOKProviderDiagnostics.curatedCatalog(for: route)
            geminiModels = catalog.map(\.id)
        } else {
            geminiModels = []
        }
        let request = TurnRequest(
            config: BYOKHarnessConfig(platform: route, apiKey: apiKey),
            threadID: thread.id,
            priorHistory: Array(thread.messages.dropLast()),
            promptText: user.text,
            attachments: user.attachments,
            now: user.createdAt,
            availableGeminiModels: geminiModels,
            checkpoint: run.checkpoint,
            readOnly: run.readOnly ?? true
        )
        await executeResumableTurn(request, executor: executor)
    }

    func splitSteering(for thread: CoachChatThread)
        -> (applied: [CoachChatMessage], unapplied: [CoachChatMessage])
    {
        guard let run = pendingRun(in: thread), !run.steering.isEmpty else { return ([], []) }
        let appliedIDs: Set<UUID>
        do {
            appliedIDs = try agent.appliedSteeringIDs(in: run.checkpoint)
        } catch {
            appliedIDs = []
        }
        let applied = run.steering.filter { appliedIDs.contains($0.id) }
        let unapplied = run.steering.filter { !appliedIDs.contains($0.id) }
        return (applied, unapplied)
    }

    func restoreUnappliedSteering(_ unapplied: [CoachChatMessage]) {
        let texts = unapplied.map(\.text).filter { !$0.isEmpty }
        guard !texts.isEmpty else { return }
        pendingPromptDraft = texts.joined(separator: "\n")
    }
}
