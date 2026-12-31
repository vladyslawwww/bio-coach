import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func applyRecovery(_ plan: PlannedActivityBlock, alternative: MissedSessionAlternative) async {
        await write(failureMessage: "Could not save this recovery choice.") {
            try await requireCurrent(plan)
            let updatedPlan = try recoveryPlan(plan, alternative: alternative)
            let change = ActivityPlanChange(
                planID: plan.id,
                before: plan,
                after: updatedPlan,
                reason: alternative.reason,
                changedAt: now()
            )
            try await persistRecovery(change, original: plan)
            try await reloadPlans()
            return alternative.kind == .rest ? "Plan closed for rest." : "Saved recovery plan."
        }
    }

    func undoRecovery(_ change: ActivityPlanChange) async {
        await write(failureMessage: "This plan changed again, so the undo is no longer current.") {
            try await requireCurrentRecoveryChange(change)
            try await undoRecoveryChange(change)
            try await reloadPlans()
            return "Undid the latest plan change."
        }
    }

    private func recoveryPlan(
        _ plan: PlannedActivityBlock,
        alternative: MissedSessionAlternative
    ) throws -> PlannedActivityBlock? {
        guard alternative.kind != .rest else { return nil }
        guard let startDate = alternative.startDate, let endDate = alternative.endDate else {
            throw ActivityPlanConflict.invalidDuration
        }
        return PlannedActivityBlock(
            id: plan.id,
            activityKind: alternative.kind == .shorter ? .minimumViableSession : plan.activityKind,
            startDate: startDate,
            endDate: endDate,
            calendarEventId: plan.calendarEventId,
            targetCalendarId: plan.targetCalendarId,
            reservationKey: plan.reservationKey,
            createdAt: plan.createdAt,
            customCommitmentID: plan.customCommitmentID,
            customTitle: plan.customTitle,
            customCriteria: plan.customCriteria,
            customAvailabilityStartMinute: plan.customAvailabilityStartMinute,
            customAvailabilityEndMinute: plan.customAvailabilityEndMinute,
            location: plan.location,
            notes: plan.notes
        )
    }

    private func persistRecovery(
        _ change: ActivityPlanChange,
        original plan: PlannedActivityBlock
    ) async throws {
        guard let updatedPlan = change.after else {
            try await persistRestRecovery(change, original: plan)
            return
        }
        guard plan.calendarEventId != nil else {
            _ = try await repository.apply(change)
            return
        }
        try await source.updateOwnedEvent(for: updatedPlan)
        try await withRollback {
            _ = try await repository.apply(change)
        } rollback: { [source] in
            try await source.updateOwnedEvent(for: plan)
        }
    }

    private func persistRestRecovery(
        _ change: ActivityPlanChange,
        original plan: PlannedActivityBlock
    ) async throws {
        guard let eventId = plan.calendarEventId else {
            _ = try await repository.apply(change)
            return
        }
        guard plan.targetCalendarId != nil else { throw CalendarSyncError.calendarNotFound }
        _ = try await repository.apply(change)
        try await withRollback {
            try await source.deleteOwnedEvent(eventId: eventId, planId: plan.id)
        } rollback: { [repository] in
            try await repository.rollbackUncommittedChange(change)
        }
    }

    private func requireCurrentRecoveryChange(_ change: ActivityPlanChange) async throws {
        guard
            change.canUndo,
            try await repository.fetchChanges().last == change,
            try await repository.fetchAll().first(where: { $0.id == change.planID }) == change.after
        else {
            throw ActivityPlanConflict.staleUndo
        }
    }

    private func undoRecoveryChange(_ change: ActivityPlanChange) async throws {
        if change.after?.calendarEventId == nil, change.before.calendarEventId != nil {
            try await restoreUnlinkedRecovery(change)
        } else if let after = change.after, change.before.calendarEventId != nil {
            try await source.updateOwnedEvent(for: change.before)
            try await withRollback {
                _ = try await repository.undo(
                    changeID: change.id,
                    changedAt: now(),
                    undoID: UUID(),
                    restoring: change.before
                )
            } rollback: { [source] in
                try await source.updateOwnedEvent(for: after)
            }
        } else {
            _ = try await repository.undo(
                changeID: change.id,
                changedAt: now(),
                undoID: UUID(),
                restoring: change.before
            )
        }
    }

    private func restoreUnlinkedRecovery(_ change: ActivityPlanChange) async throws {
        guard let calendarId = change.before.targetCalendarId else {
            throw CalendarSyncError.calendarNotFound
        }
        let eventId = try await source.saveOwnedEvent(for: change.before, inCalendarId: calendarId)
        let restored = change.before.withCalendarLink(eventId: eventId, calendarId: calendarId)
        try await withRollback {
            _ = try await repository.undo(
                changeID: change.id,
                changedAt: now(),
                undoID: UUID(),
                restoring: restored
            )
        } rollback: { [source] in
            try await source.deleteOwnedEvent(eventId: eventId, planId: change.planID)
        }
    }
}
