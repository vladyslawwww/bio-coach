import BioCoachCoach
import BioCoachDomain
import Foundation

extension CoachHarnessStore {
    func executeTurn(_ request: TurnRequest, executor: BioCoachAppToolExecutor) async {
        let previousAccess = executor.reviewOnly
        executor.reviewOnly = request.readOnly
        defer { executor.reviewOnly = previousAccess }
        do {
            let input = try await turnInput(for: request)
            let reply = try await agent.runTurn(
                input,
                executor: executor,
                resumeFrom: request.checkpoint,
                saveCheckpoint: { [weak self] checkpoint in
                    guard let self else { throw CancellationError() }
                    try await saveRunCheckpoint(checkpoint, request: request)
                },
                queuedSteering: { [weak self] in await self?.steering(for: request.threadID) ?? [] },
                onEvent: { [weak self] event in await self?.recordTurnEvent(event, request: request) }
            )
            try await finishRun(reply, threadID: request.threadID)
            await syncPostTurnState(executor: executor)
        } catch BYOKHarnessTurnError.cancelled {
            await saveDraftIfNeeded(threadID: request.threadID)
            return
        } catch let BYOKHarnessTurnError.failed(underlying, partialActions) {
            await saveDraftIfNeeded(threadID: request.threadID)
            await handlePartialFailure(
                underlying,
                partialActions: partialActions,
                platformName: request.config.platform.displayName,
                threadID: request.threadID,
                executor: executor
            )
        } catch is CancellationError {
            await saveDraftIfNeeded(threadID: request.threadID)
            return
        } catch let error as BYOKCoachError {
            await saveDraftIfNeeded(threadID: request.threadID)
            errorMessage = error.userFacingMessage(platformName: request.config.platform.displayName)
        } catch {
            errorMessage = "No reply came back. Check your API key, model name and connection."
        }
    }

    private func turnInput(for request: TurnRequest) async throws -> BYOKHarnessTurnInput {
        async let savedMemories = memoryRepo.loadMemories()
        async let savedStyle = styleRepo.load()
        let latestMemories = try await savedMemories
        let latestStyle = try await savedStyle ?? .standard
        memories = latestMemories
        trainingStyle = latestStyle
        return BYOKHarnessTurnInput(
            config: request.config,
            history: request.priorHistory,
            memories: latestMemories,
            trainingStyle: latestStyle,
            userPrompt: request.promptText,
            attachments: request.attachments,
            now: request.now,
            availableGeminiModels: request.availableGeminiModels
        )
    }

    private func handlePartialFailure(
        _ underlying: BYOKCoachError,
        partialActions: [CoachToolActionRecord],
        platformName: String,
        threadID: UUID,
        executor: BioCoachAppToolExecutor
    ) async {
        if !partialActions.isEmpty, threads.first(where: { $0.id == threadID })?.pendingTurn == nil {
            let fallback = CoachChatMessage(
                role: .assistant,
                text: "Provider failed after running actions below. You can undo any change.",
                toolActions: partialActions,
                createdAt: Date()
            )
            await appendOrPreserveUndo(fallback, to: threadID)
        }
        await syncPostTurnState(executor: executor)
        errorMessage = underlying.userFacingMessage(platformName: platformName)
    }

    private func finishRun(_ reply: CoachChatMessage, threadID: UUID) async throws {
        guard let thread = threads.first(where: { $0.id == threadID }) else { throw CancellationError() }
        let (applied, unapplied) = splitSteering(for: thread)
        let steered = applied.reduce(thread) { $0.appending($1) }
        let finished = steered.appending(reply).savingPendingTurn(nil)
        try await persistRunThread(finished)
        draftResponse = ""
        restoreUnappliedSteering(unapplied)
    }

    private func appendOrPreserveUndo(_ message: CoachChatMessage, to threadID: UUID) async {
        if !deletedThreadIDs.contains(threadID), let latest = threads.first(where: { $0.id == threadID }) {
            await persist(latest.appending(message))
            return
        }
        guard message.toolActions.contains(where: \.isMutation) else { return }
        let recovery = CoachChatThread(
            title: "Recovered actions",
            messages: [message],
            createdAt: message.createdAt
        )
        await persist(recovery)
        activeThreadID = recovery.id
    }
}
