public import BioCoachDomain
public import Foundation

public extension ActivityPlanRepository {
    @discardableResult
    func undo(changeID: UUID, changedAt: Date, undoID: UUID = UUID()) throws -> ActivityPlanChange {
        try undo(changeID: changeID, changedAt: changedAt, undoID: undoID, restoring: nil)
    }

    @discardableResult
    func undo(
        changeID: UUID,
        changedAt: Date,
        undoID: UUID = UUID(),
        restoring restoredPlan: PlannedActivityBlock?
    ) throws -> ActivityPlanChange {
        let archive = try read()
        guard let change = archive.changes.last, change.id == changeID, change.canUndo else {
            throw ActivityPlanConflict.staleUndo
        }
        let current = archive.plans.first(where: { $0.id == change.planID })
        guard current == change.after else { throw ActivityPlanConflict.staleUndo }
        let plan = restoredPlan ?? change.before
        guard plan.id == change.before.id, plan.withCalendarLink(
            eventId: change.before.calendarEventId,
            calendarId: change.before.targetCalendarId
        ) == change.before else {
            throw ActivityPlanConflict.staleUndo
        }
        try validateNoOverlap(plan, plans: archive.plans)
        let restored = archive.plans.filter { $0.id != change.planID } + [plan]
        let reversal = ActivityPlanChange(
            id: undoID,
            planID: change.planID,
            before: plan,
            after: plan,
            reason: "Undid change: \(change.reason)",
            changedAt: changedAt,
            undoesChangeID: change.id
        )
        try write(
            restored.sorted { $0.startDate < $1.startDate },
            changes: archive.changes + [reversal],
            matches: archive.matches
        )
        return reversal
    }
}
