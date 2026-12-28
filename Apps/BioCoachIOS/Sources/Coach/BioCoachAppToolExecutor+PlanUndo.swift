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
        let current = await loadPlansSafe().first { $0.id == block.id }
        do {
            try await planRepository.insert(block)
            try await syncUpdatedCalendarOrRollback(moved: block, previous: current ?? block)
            onDataChanged()
            return true
        } catch { return false }
    }

    func undoRestoreDeletedPlan(base64: String) async -> Bool {
        guard let block: PlannedActivityBlock = decodeUndoPayload(base64: base64) else { return false }
        if block.calendarEventId != nil, let calendarId = block.targetCalendarId {
            return await restoreLinkedDeletedPlan(block, inCalendarId: calendarId)
        }
        guard await insertPlanSilently(block) else { return false }
        onDataChanged()
        return true
    }

    func undoDeletePlan(id: UUID) async -> Bool {
        let existing = await loadPlansSafe().first { $0.id == id }
        do {
            try await planRepository.delete(id: id)
            if let existing {
                try await deleteCalendarEventOrRollback(for: existing)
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

    private func restoreLinkedDeletedPlan(
        _ block: PlannedActivityBlock,
        inCalendarId calendarId: String
    ) async -> Bool {
        do {
            let newEventId = try await calendarSource.saveOwnedEvent(for: block, inCalendarId: calendarId)
            let linked = block.withCalendarLink(eventId: newEventId, calendarId: calendarId)
            guard await insertPlanSilently(linked) else {
                await deleteOwnedEventSilently(eventId: newEventId, planId: block.id)
                return false
            }
            onDataChanged()
            return true
        } catch { return false }
    }
}
