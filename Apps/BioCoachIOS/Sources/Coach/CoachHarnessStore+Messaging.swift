import BioCoachCoach
import BioCoachDomain
import Foundation

extension CoachHarnessStore {
    struct TurnRequest {
        let config: BYOKHarnessConfig
        let threadID: UUID
        let priorHistory: [CoachChatMessage]
        let promptText: String
        let attachments: [CoachChatAttachment]
        let now: Date
        let availableGeminiModels: [String]
        var checkpoint: Data?
        var readOnly = false
    }

    func send(
        _ text: String,
        attachments: [CoachChatAttachment] = [],
        executor: BioCoachAppToolExecutor,
        onAccepted: (() -> Void)? = nil
    ) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !attachments.isEmpty, !isThinking else { return }

        let now = Date()
        let baseThread = activeThread ?? CoachChatThread(createdAt: now)
        beginRun(threadID: baseThread.id, executor: executor)
        defer { endRun() }

        guard baseThread.pendingTurn == nil else {
            errorMessage = "Resume the interrupted turn before sending another message."
            return
        }
        let selected = (platform: platform, model: model, effort: reasoningEffort, models: discoveredModels)
        guard let apiKey = await readStoredKey(for: selected.platform), !apiKey.isEmpty else {
            errorMessage = "Add your \(selected.platform.displayName) API key in settings to chat."
            return
        }
        guard platform == selected.platform else { return }

        let config = BYOKHarnessConfig(
            platform: selected.platform,
            model: selected.model,
            apiKey: apiKey,
            reasoningEffort: selected.effort
        )
        let prompt = trimmed.isEmpty ? "Analyze the attached photo." : trimmed
        let targetThread: CoachChatThread
        do {
            targetThread = try await prepareOutgoingTurn(
                baseThread: baseThread, promptText: prompt, attachments: attachments, now: now
            )
        } catch {
            errorMessage = "Could not save your message."
            return
        }
        onAccepted?()
        let request = TurnRequest(
            config: config,
            threadID: baseThread.id,
            priorHistory: Array(targetThread.messages.dropLast()),
            promptText: prompt,
            attachments: attachments,
            now: now,
            availableGeminiModels: selected.models.map(\.id),
            readOnly: executor.reviewOnly
        )
        await executeResumableTurn(request, executor: executor)
    }

    private func prepareOutgoingTurn(
        baseThread: CoachChatThread,
        promptText: String,
        attachments: [CoachChatAttachment],
        now: Date
    ) async throws -> CoachChatThread {
        errorMessage = nil
        deletedThreadIDs.remove(baseThread.id)
        let targetThread = threads.first(where: { $0.id == baseThread.id }) ?? baseThread
        let userMsg = CoachChatMessage(
            role: .user,
            text: promptText,
            attachments: attachments,
            createdAt: now
        )
        let updated = targetThread.appending(userMsg)
        try await persistRunThread(updated)
        activeThreadID = baseThread.id
        return updated
    }

    func undo(
        action: CoachToolActionRecord,
        in message: CoachChatMessage,
        executor: BioCoachAppToolExecutor
    ) async {
        guard
            let payload = action.undoPayload, !action.isUndone, let thread = activeThread,
            thread.id != activeTurnThreadID
        else { return }
        let succeeded = await executor.undo(payload: payload)
        guard succeeded else {
            errorMessage = "Could not undo \(action.title)."
            return
        }
        guard let latest = threads.first(where: { $0.id == thread.id }) else { return }
        let updated = latest.markingToolActionUndone(messageID: message.id, actionID: action.id)
        await persist(updated)
        await syncPostTurnState(executor: executor)
    }
}
