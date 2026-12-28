import BioCoachCoach
import BioCoachDomain
import Foundation

extension CoachHarnessStore {
    func startNewThread() {
        let fresh = CoachChatThread(createdAt: Date())
        threads.insert(fresh, at: 0)
        activeThreadID = fresh.id
        errorMessage = nil
    }

    func deleteThread(id: UUID) async {
        do {
            try await threadRepo.delete(id: id)
            threads.removeAll { $0.id == id }
            if activeThreadID == id {
                activeThreadID = threads.first?.id
            }
        } catch {
            errorMessage = "Could not delete chat."
        }
    }

    func deleteMemory(id: UUID) async {
        do {
            try await memoryRepo.delete(id: id)
            memories.removeAll { $0.id == id }
        } catch {
            errorMessage = "Could not delete memory."
        }
    }

    func send(_ text: String, executor: BioCoachAppToolExecutor) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isThinking else { return }
        guard let apiKey = await readStoredKey(), !apiKey.isEmpty else {
            errorMessage = "Add your \(platform.displayName) API key in settings to chat."
            return
        }

        errorMessage = nil
        let now = Date()
        var thread = activeThread ?? CoachChatThread(createdAt: now)
        let priorHistory = thread.messages
        thread = thread.appending(CoachChatMessage(role: .user, text: trimmed, createdAt: now))
        await persist(thread)
        activeThreadID = thread.id

        isThinking = true
        defer { isThinking = false }

        do {
            let latestMemories = try await memoryRepo.loadMemories()
            memories = latestMemories
            let input = BYOKHarnessTurnInput(
                config: BYOKHarnessConfig(platform: platform, model: model, apiKey: apiKey),
                history: priorHistory,
                memories: latestMemories,
                userPrompt: trimmed,
                now: Date()
            )
            let reply = try await agent.runTurn(input, executor: executor)
            thread = thread.appending(reply)
            await persist(thread)
            memories = try await memoryRepo.loadMemories()
        } catch {
            errorMessage = "Request failed. Check your API key, model name, and connection."
        }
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
        let updated = thread.markingToolActionUndone(messageID: message.id, actionID: action.id)
        await persist(updated)
        do {
            memories = try await memoryRepo.loadMemories()
        } catch {}
    }

    private func persist(_ thread: CoachChatThread) async {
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
