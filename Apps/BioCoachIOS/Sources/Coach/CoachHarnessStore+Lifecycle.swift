import BioCoachAnalytics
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
        guard activeTurnThreadID != id else {
            errorMessage = "Wait for Coach to finish before deleting this chat."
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

    func refreshProactiveSignals(executor: BioCoachAppToolExecutor) async {
        proactiveSignals = await executor.computeProactiveSignals()
        if let due = CoachFollowUp.due, due <= Date(), !isThinking {
            CoachFollowUp.consume()
            if proactiveAutoCheckIn, hasAPIKey {
                executor.reviewOnly = true
                defer { executor.reviewOnly = false }
                await send(
                    "Review my goals, recent training and recovery. Read only. Suggest one next step.",
                    executor: executor
                )
            } else {
                pendingPromptDraft = "Review my recent training and progress toward my goals."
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
}
