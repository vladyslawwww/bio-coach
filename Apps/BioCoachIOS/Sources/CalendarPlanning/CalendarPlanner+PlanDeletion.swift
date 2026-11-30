import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func delete(_ plan: PlannedActivityBlock) async {
        await write(failureMessage: "Could not delete the plan.") {
            try await requireCurrent(plan)
            dismissDeletionConfirmation(for: plan.id)
            if plan.calendarEventId != nil, plan.targetCalendarId == nil {
                throw CalendarSyncError.calendarNotFound
            }
            try await repository.delete(id: plan.id)
            if let eventId = plan.calendarEventId {
                try await withRollback {
                    try await source.deleteOwnedEvent(eventId: eventId, planId: plan.id)
                } rollback: { [repository] in
                    try await repository.insert(plan)
                }
            }
            undoHistory.append(.delete(plan))
            return "Deleted plan."
        }
    }

    func undo() async {
        await write(failureMessage: "Could not undo the last change.") {
            guard let action = undoHistory.last else { return message }
            switch action {
            case let .edit(before, after):
                try await replace(after, with: before)
            case let .delete(plan):
                try await restore(plan)
            }
            undoHistory.removeLast()
            return "Undid the last change."
        }
    }

    func retryRepair() async {
        guard let repair = writes.repair else { return }
        await write(failureMessage: "Could not repair the last change.", repairing: true) {
            try await repair()
            writes.repair = nil
            return "Repaired the last change. You can try again."
        }
    }

    func requireCurrent(_ plan: PlannedActivityBlock) async throws {
        guard try await repository.fetchAll().first(where: { $0.id == plan.id }) == plan else {
            throw WriteError.stalePlan
        }
    }
}
