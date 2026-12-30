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
        let now: Date
        let availableGeminiModels: [String]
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
        isThinking = true
        activeTurnThreadID = baseThread.id
        liveActivitySteps = []
        defer {
            isThinking = false
            activeTurnThreadID = nil
            liveActivitySteps = []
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
        let targetThread = await prepareOutgoingTurn(
            baseThread: baseThread,
            promptText: trimmed.isEmpty ? "Analyze the attached photo." : trimmed,
            attachments: attachments,
            now: now,
            onAccepted: onAccepted
        )
        let request = TurnRequest(
            config: config,
            threadID: baseThread.id,
            priorHistory: Array(targetThread.messages.dropLast()),
            promptText: trimmed.isEmpty ? "Analyze the attached photo." : trimmed,
            attachments: attachments,
            now: now,
            availableGeminiModels: selected.models.map(\.id)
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
                now: request.now,
                availableGeminiModels: request.availableGeminiModels
            )
            let reply = try await agent.runTurn(input, executor: executor) { [weak self] event in
                await MainActor.run {
                    self?.recordLiveEvent(event)
                }
            }
            await appendOrPreserveUndo(reply, to: request.threadID)
            await syncPostTurnState(executor: executor)
        } catch let BYOKHarnessTurnError.cancelled(actions) {
            await handlePartialCancellation(actions: actions, threadID: request.threadID, executor: executor)
        } catch let BYOKHarnessTurnError.failed(underlying, partialActions) {
            await handlePartialFailure(
                underlying,
                partialActions: partialActions,
                platformName: request.config.platform.displayName,
                threadID: request.threadID,
                executor: executor
            )
        } catch is CancellationError {
            return
        } catch let error as BYOKCoachError {
            errorMessage = error.userFacingMessage(platformName: request.config.platform.displayName)
        } catch {
            errorMessage = "Request failed. Check your API key, model name, and connection."
        }
    }

    private func handlePartialCancellation(
        actions: [CoachToolActionRecord],
        threadID: UUID,
        executor: BioCoachAppToolExecutor
    ) async {
        let reply = CoachChatMessage(
            role: .assistant,
            text: "The reply was cancelled. Completed actions are below.",
            toolActions: actions,
            createdAt: Date()
        )
        await appendOrPreserveUndo(reply, to: threadID)
        await syncPostTurnState(executor: executor)
    }

    private func handlePartialFailure(
        _ underlying: BYOKCoachError,
        partialActions: [CoachToolActionRecord],
        platformName: String,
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
        let reason = underlying.userFacingMessage(platformName: platformName)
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
}
