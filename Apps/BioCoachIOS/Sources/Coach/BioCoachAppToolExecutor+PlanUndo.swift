import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func undoRestoreStyle(base64: String) async -> Bool {
        guard let style: TrainingStylePreferences = decodeUndoPayload(base64: base64) else { return false }
        do {
            try await styleRepository.save(style)
            fitNotes.applyTrainingStyle(style)
            return true
        } catch { return false }
    }

    func undoRestorePlan(base64: String) async -> Bool {
        guard let block: PlannedActivityBlock = decodeUndoPayload(base64: base64) else { return false }
        do {
            try await serializedPlanWrite {
                guard let current = await loadPlansSafe().first(where: { $0.id == block.id }) else {
                    try await restoreMissingPlan(block)
                    return
                }
                let liveLinked = block.withCalendarLink(
                    eventId: current.calendarEventId,
                    calendarId: current.targetCalendarId
                )
                try await planRepository.insert(liveLinked)
                try await syncUpdatedCalendarOrRollback(moved: liveLinked, previous: current)
            }
            onDataChanged()
            return true
        } catch { return false }
    }

    func undoRestoreDeletedPlan(base64: String) async -> Bool {
        guard let block: PlannedActivityBlock = decodeUndoPayload(base64: base64) else { return false }
        do {
            try await serializedPlanWrite {
                try await restoreMissingPlan(block)
            }
            onDataChanged()
            return true
        } catch { return false }
    }

    func undoDeletePlan(id: UUID) async -> Bool {
        do {
            try await serializedPlanWrite {
                let existing = await loadPlansSafe().first { $0.id == id }
                try await planRepository.delete(id: id)
                if let existing {
                    try await deleteCalendarEventOrRollback(for: existing)
                }
            }
            onDataChanged()
            return true
        } catch { return false }
    }

    func undoDeleteMemory(id: UUID) async -> Bool {
        do {
            try await memoryRepository.delete(id: id)
            return true
        } catch { return false }
    }
}
