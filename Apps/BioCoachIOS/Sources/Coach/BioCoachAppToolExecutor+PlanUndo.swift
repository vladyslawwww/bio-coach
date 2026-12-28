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
            try await planRepository.delete(id: block.id)
            try await planRepository.insert(block)
            if block.calendarEventId != nil {
                do { try await calendarSource.updateOwnedEvent(for: block) } catch {}
            }
            onDataChanged()
            return true
        } catch { return false }
    }

    func undoDeletePlan(id: UUID) async -> Bool {
        let existing = await loadPlansSafe().first { $0.id == id }
        do {
            try await planRepository.delete(id: id)
            if let eventId = existing?.calendarEventId {
                do { try await calendarSource.deleteOwnedEvent(eventId: eventId, planId: id) } catch {}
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
