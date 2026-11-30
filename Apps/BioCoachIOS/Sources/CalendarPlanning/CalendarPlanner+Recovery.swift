import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func applyRecovery(_ plan: PlannedActivityBlock, alternative: MissedSessionAlternative) async {
        await write(failureMessage: "Could not save this recovery choice.") {
            guard try await repository.fetchAll().first(where: { $0.id == plan.id }) == plan else {
                throw WriteError.stalePlan
            }
            let updatedPlan: PlannedActivityBlock?
            switch alternative.kind {
            case .shorter, .later:
                guard let startDate = alternative.startDate, let endDate = alternative.endDate else {
                    throw ActivityPlanConflict.invalidDuration
                }
                updatedPlan = PlannedActivityBlock(
                    id: plan.id,
                    activityKind: alternative.kind == .shorter ? .minimumViableSession : plan.activityKind,
                    startDate: startDate,
                    endDate: endDate,
                    calendarEventId: plan.calendarEventId,
                    targetCalendarId: plan.targetCalendarId,
                    reservationKey: plan.reservationKey,
                    createdAt: plan.createdAt
                )
            case .rest:
                updatedPlan = nil
            }
            let change = ActivityPlanChange(
                planID: plan.id,
                before: plan,
                after: updatedPlan,
                reason: alternative.reason,
                changedAt: Date()
            )
            _ = try await repository.apply(change)
            try await reloadPlans()
            return alternative.kind == .rest ? "Plan closed for rest." : "Saved recovery plan."
        }
    }

    func undoRecovery(_ change: ActivityPlanChange) async {
        await write(failureMessage: "This plan changed again, so the undo is no longer current.") {
            _ = try await repository.undo(changeID: change.id, changedAt: Date(), undoID: UUID())
            try await reloadPlans()
            return "Undid the latest plan change."
        }
    }
}
