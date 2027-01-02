import Foundation
import SpindleAnalytics
import SpindleDomain

extension ClewHarnessStore {
    func startNewThread() {
        let fresh = ClewChatThread(createdAt: Date())
        threads.insert(fresh, at: 0)
        activeThreadID = fresh.id
        errorMessage = nil
        openedPatternID = nil
    }

    /// Shows the pattern a notification was about, in an empty chat.
    func showPattern(_ id: String) {
        if activeThread?.messages.isEmpty != true {
            startNewThread()
        }
        openedPatternID = id
    }

    func deleteThread(id: UUID) async {
        guard activeTurnThreadID != id else {
            errorMessage = "Wait for Clew to finish before deleting this chat."
            return
        }
        deletedThreadIDs.insert(id)
        threads.removeAll { $0.id == id }
        if activeThreadID == id {
            activeThreadID = threads.first?.id
        }
        do {
            try await threadRepo.delete(id: id)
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

    func refreshProactiveSignals(executor: SpindleAppToolExecutor) async {
        proactiveSignals = await executor.computeProactiveSignals(opened: openedPatternID)
        if let due = ClewFollowUp.due, due <= Date(), !isThinking {
            let topic = ClewFollowUp.topic ?? "my recent training and progress toward my goals"
            ClewFollowUp.consume()
            if proactiveAutoCheckIn, hasAPIKey {
                executor.reviewOnly = true
                defer { executor.reviewOnly = false }
                await send(
                    "We planned to look at: \(topic). Read only. Suggest one next step.",
                    executor: executor
                )
            } else {
                pendingPromptDraft = "We planned to look at: \(topic)."
            }
            return
        }
        guard
            proactiveAutoCheckIn,
            hasAPIKey,
            !isThinking,
            let topSignal = proactiveSignals.first,
            topSignal.priority >= 80
        else { return }
        let todayID = DailyHealthSnapshot.dayIdentifier(for: Date(), calendar: .current)
        guard lastProactiveDayID != todayID else { return }
        lastProactiveDayID = todayID
        UserDefaults.standard.set(todayID, forKey: Self.lastProactiveDayDefaultsKey)
        executor.reviewOnly = true
        defer { executor.reviewOnly = false }
        await send(topSignal.prompt, attachments: [], executor: executor)
    }

    func hidePattern(_ id: String) {
        HiddenPatterns.ids.append(id)
        proactiveSignals.removeAll { $0.patternID == id }
    }

    func syncPostTurnState(executor: SpindleAppToolExecutor) async {
        do {
            memories = try await memoryRepo.loadMemories()
            trainingStyle = try await styleRepo.load() ?? .standard
            executor.fitNotes.applyTrainingStyle(trainingStyle)
        } catch {}
        proactiveSignals = await executor.computeProactiveSignals(opened: openedPatternID)
    }

    func persist(_ thread: ClewChatThread) async {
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
