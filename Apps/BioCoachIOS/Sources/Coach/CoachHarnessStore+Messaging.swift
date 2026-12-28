import BioCoachCoach
import BioCoachDomain
import Foundation

extension CoachHarnessStore {
    private struct TurnRequest {
        let config: BYOKHarnessConfig
        let threadID: UUID
        let priorHistory: [CoachChatMessage]
        let promptText: String
        let attachments: [CoachChatAttachment]
    }

    func send(
        _ text: String,
        attachments: [CoachChatAttachment] = [],
        executor: BioCoachAppToolExecutor,
        onAccepted: (() -> Void)? = nil
    ) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !attachments.isEmpty, !isThinking else { return }

        executor.verifiedVideos = [:]
        executor.researchImages = [:]
        executor.readExternalContent = false
        // Reserve the turn and target thread synchronously before any await.
        let now = Date()
        let baseThread = activeThread ?? CoachChatThread(createdAt: now)
        let threadID = baseThread.id
        isThinking = true
        activeTurnThreadID = threadID
        defer {
            isThinking = false
            activeTurnThreadID = nil
        }

        let selectedPlatform = platform
        let selectedModel = model
        guard let apiKey = await readStoredKey(for: selectedPlatform), !apiKey.isEmpty else {
            errorMessage = "Add your \(selectedPlatform.displayName) API key in settings to chat."
            return
        }

        onAccepted?()
        errorMessage = nil
        deletedThreadIDs.remove(threadID)
        let targetThread = threads.first(where: { $0.id == threadID }) ?? baseThread
        let promptText = trimmed.isEmpty ? "Analyze the attached photo." : trimmed
        let userMsg = CoachChatMessage(
            role: .user,
            text: promptText,
            attachments: attachments,
            createdAt: now
        )
        await persist(targetThread.appending(userMsg))
        activeThreadID = threadID

        let request = TurnRequest(
            config: BYOKHarnessConfig(platform: selectedPlatform, model: selectedModel, apiKey: apiKey),
            threadID: threadID,
            priorHistory: targetThread.messages,
            promptText: promptText,
            attachments: attachments
        )
        await executeTurn(request, executor: executor)
    }

    func undo(
        action: CoachToolActionRecord,
        in message: CoachChatMessage,
        executor: BioCoachAppToolExecutor
    ) async {
        guard let payload = action.undoPayload, !action.isUndone, let thread = activeThread else { return }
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

    private func executeTurn(_ request: TurnRequest, executor: BioCoachAppToolExecutor) async {
        do {
            let latestMemories = try await memoryRepo.loadMemories()
            let latestStyle = try await styleRepo.load() ?? .standard
            memories = latestMemories
            trainingStyle = latestStyle
            let input = BYOKHarnessTurnInput(
                config: request.config,
                history: request.priorHistory,
                memories: latestMemories,
                trainingStyle: latestStyle,
                userPrompt: request.promptText,
                attachments: request.attachments,
                now: Date()
            )
            let reply = try await agent.runTurn(input, executor: executor)
            await appendOrPreserveUndo(reply, to: request.threadID)
            await syncPostTurnState(executor: executor)
        } catch let BYOKHarnessTurnError.failed(_, partialActions) {
            await handlePartialFailure(partialActions, threadID: request.threadID, executor: executor)
        } catch {
            errorMessage = "Request failed. Check your API key, model name, and connection."
        }
    }

    private func handlePartialFailure(
        _ partialActions: [CoachToolActionRecord],
        threadID: UUID,
        executor: BioCoachAppToolExecutor
    ) async {
        if !partialActions.isEmpty {
            let fallback = CoachChatMessage(
                role: .assistant,
                text: "Provider failed after running actions below. You can undo any change.",
                toolActions: partialActions,
                createdAt: Date()
            )
            await appendOrPreserveUndo(fallback, to: threadID)
        }
        await syncPostTurnState(executor: executor)
        errorMessage = "Request failed mid-turn. Any completed actions can be undone above."
    }

    private func appendOrPreserveUndo(_ message: CoachChatMessage, to threadID: UUID) async {
        if !deletedThreadIDs.contains(threadID), let latest = threads.first(where: { $0.id == threadID }) {
            await persist(latest.appending(message))
            return
        }
        guard message.toolActions.contains(where: \.isMutation) else { return }
        let recovery = CoachChatThread(
            title: "Recovered Actions",
            messages: [message],
            createdAt: message.createdAt
        )
        await persist(recovery)
        activeThreadID = recovery.id
    }

    private func syncPostTurnState(executor: BioCoachAppToolExecutor) async {
        do {
            memories = try await memoryRepo.loadMemories()
            trainingStyle = try await styleRepo.load() ?? .standard
            executor.fitNotes.applyTrainingStyle(trainingStyle)
        } catch {}
        proactiveSignals = await executor.computeProactiveSignals()
    }

    private func persist(_ thread: CoachChatThread) async {
        guard !deletedThreadIDs.contains(thread.id) else { return }
        if let idx = threads.firstIndex(where: { $0.id == thread.id }) {
            threads[idx] = thread
        } else {
            threads.insert(thread, at: 0)
        }
        do {
            try await threadRepo.save(thread)
        } catch {
            errorMessage = "Could not save conversation."
        }
    }
}
