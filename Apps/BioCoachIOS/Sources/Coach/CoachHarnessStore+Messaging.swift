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
        liveActivitySteps = []
        defer {
            isThinking = false
            activeTurnThreadID = nil
            liveActivitySteps = []
        }

        let selectedPlatform = platform
        guard let apiKey = await readStoredKey(for: selectedPlatform), !apiKey.isEmpty else {
            errorMessage = "Add your \(selectedPlatform.displayName) API key in settings to chat."
            return
        }

        let config = BYOKHarnessConfig(
            platform: platform,
            model: model,
            apiKey: apiKey,
            reasoningEffort: reasoningEffort
        )
        let targetThread = await prepareOutgoingTurn(
            baseThread: baseThread,
            promptText: trimmed.isEmpty ? "Analyze the attached photo." : trimmed,
            attachments: attachments,
            now: now,
            onAccepted: onAccepted
        )
        let request = TurnRequest(
            config: config,
            threadID: threadID,
            priorHistory: Array(targetThread.messages.dropLast()),
            promptText: trimmed.isEmpty ? "Analyze the attached photo." : trimmed,
            attachments: attachments
        )
        await executeTurn(request, executor: executor)
    }

    private func prepareOutgoingTurn(
        baseThread: CoachChatThread,
        promptText: String,
        attachments: [CoachChatAttachment],
        now: Date,
        onAccepted: (() -> Void)?
    ) async -> CoachChatThread {
        onAccepted?()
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
        await persist(updated)
        activeThreadID = baseThread.id
        return updated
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
            let reply = try await agent.runTurn(input, executor: executor) { [weak self] event in
                await MainActor.run {
                    self?.recordLiveEvent(event)
                }
            }
            await appendOrPreserveUndo(reply, to: request.threadID)
            await syncPostTurnState(executor: executor)
        } catch let BYOKHarnessTurnError.failed(underlying, partialActions) {
            await handlePartialFailure(
                underlying,
                partialActions: partialActions,
                threadID: request.threadID,
                executor: executor
            )
        } catch let error as BYOKCoachError {
            errorMessage = error.userFacingMessage(platformName: request.config.platform.displayName)
        } catch {
            errorMessage = "Request failed. Check your API key, model name, and connection."
        }
    }

    private func handlePartialFailure(
        _ underlying: BYOKCoachError,
        partialActions: [CoachToolActionRecord],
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
        let reason = underlying.userFacingMessage(platformName: platform.displayName)
        errorMessage = "Request failed mid-turn (\(reason)) Any completed actions can be undone above."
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
