import Foundation
import SpindleCoach
import SpindleDomain

extension CoachHarnessStore {
    struct PendingRun: Codable {
        let platform: String
        let checkpoint: Data
        var draft: String
        var steering: [CoachChatMessage] = []
        var readOnly: Bool?
        var reasoningSummary: String?
    }

    func pendingRun(in thread: CoachChatThread?) -> PendingRun? {
        guard let data = thread?.pendingTurn else { return nil }
        do {
            return try JSONDecoder().decode(PendingRun.self, from: data)
        } catch {
            return nil
        }
    }

    func saveRunCheckpoint(_ checkpoint: Data, request: TurnRequest) async throws {
        let canPersistDraft = BYOKHarnessAgent.checkpointAllowsDraft(checkpoint)
        try await saveRun(
            PendingRun(
                platform: request.config.platform.rawValue,
                checkpoint: checkpoint,
                draft: canPersistDraft ? draftResponse : "",
                steering: steering(for: request.threadID),
                readOnly: request.readOnly,
                reasoningSummary: canPersistDraft && !reasoningSummary.isEmpty ? reasoningSummary : nil
            ),
            threadID: request.threadID
        )
    }

    func queueSteering(_ text: String, attachments: [CoachChatAttachment]) async -> Bool {
        guard
            acceptsSteering, let thread = activeThread, thread.id == activeTurnThreadID,
            var run = pendingRun(in: thread)
        else { return false }
        run.steering.append(CoachChatMessage(
            role: .user,
            text: text,
            attachments: attachments,
            createdAt: Date()
        ))
        do {
            try await saveRun(run, threadID: thread.id)
            return true
        } catch {
            errorMessage = "Could not add that to the reply in progress."
            return false
        }
    }

    func steering(for threadID: UUID) -> [CoachChatMessage] {
        pendingRun(in: threads.first(where: { $0.id == threadID }))?.steering ?? []
    }

    func recordTurnEvent(_ event: BYOKTurnEvent, request: TurnRequest) async {
        recordLiveEvent(event, from: request.config.platform)
        guard
            case .textDelta = event,
            let run = pendingRun(in: threads.first(where: { $0.id == request.threadID })),
            run.draft.isEmpty || draftResponse.utf8.count - run.draft.utf8.count >= 512
        else { return }
        await saveDraftIfNeeded(threadID: request.threadID)
    }

    func saveDraftIfNeeded(threadID: UUID) async {
        guard
            var run = pendingRun(in: threads.first(where: { $0.id == threadID })),
            BYOKHarnessAgent.checkpointAllowsDraft(run.checkpoint),
            !draftResponse.isEmpty || !reasoningSummary.isEmpty,
            run.draft != draftResponse || (run.reasoningSummary ?? "") != reasoningSummary
        else { return }
        run.draft = draftResponse
        run.reasoningSummary = reasoningSummary.isEmpty ? nil : reasoningSummary
        do {
            try await saveRun(run, threadID: threadID)
        } catch {
            errorMessage = "Could not save the partial response."
        }
    }

    private func saveRun(_ run: PendingRun, threadID: UUID) async throws {
        guard let thread = threads.first(where: { $0.id == threadID }) else { throw CancellationError() }
        try await persistRunThread(thread.savingPendingTurn(JSONEncoder().encode(run)))
    }

    func persistRunThread(_ thread: CoachChatThread) async throws {
        guard !deletedThreadIDs.contains(thread.id) else { throw CancellationError() }
        let previousThread = threads.first { $0.id == thread.id }
        if let index = threads.firstIndex(where: { $0.id == thread.id }) {
            threads[index] = thread
        } else {
            threads.insert(thread, at: 0)
        }
        let previousWrite = runPersistenceTask
        let repo = threadRepo
        let write = Task {
            if let previousWrite {
                _ = await previousWrite.result
            }
            try await repo.save(thread)
        }
        runPersistenceTask = write
        do {
            try await write.value
        } catch {
            if let index = threads.firstIndex(of: thread) {
                if let previousThread {
                    threads[index] = previousThread
                } else {
                    threads.remove(at: index)
                }
            }
            throw error
        }
    }
}
