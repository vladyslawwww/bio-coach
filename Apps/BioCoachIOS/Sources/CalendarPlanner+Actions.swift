import BioCoachDomain
import BioCoachPersistence
import Foundation

extension CalendarPlanner {
    func save(activity: PlannedActivityKind, exportToCalendar: Bool = false) async {
        guard let suggestion else { return }
        let kind = suggestion.duration == 900 && activity == .gym ? .minimumViableSession : activity
        let plan = PlannedActivityBlock(
            activityKind: kind,
            startDate: suggestion.start,
            endDate: suggestion.end,
            createdAt: Date()
        )
        clearSuggestion()
        guard await insert(plan), exportToCalendar, let calendarId = targetCalendarId else { return }
        await exportPlan(
            plan,
            to: calendarId,
            failureMessage: "Calendar export failed. Saved locally instead."
        )
    }

    func convertToMVS(_ plan: PlannedActivityBlock) async {
        await updateOwnedPlan(
            plan.convertedToMVS(),
            successMessage: "Converted to a 15-minute Minimum Viable Session."
        )
    }

    func reschedule(_ plan: PlannedActivityBlock, by offset: TimeInterval) async {
        await updateOwnedPlan(plan.rescheduled(by: offset), successMessage: "Rescheduled plan.")
    }

    func delete(_ plan: PlannedActivityBlock) async {
        await removeLinkedEvent(for: plan)
        do {
            try await repository.delete(id: plan.id)
            deletedPlans.append(plan.withCalendarLink(eventId: nil, calendarId: plan.targetCalendarId))
            await load()
        } catch {
            message = "Could not delete the plan."
        }
    }

    func undoDelete() async {
        guard let plan = deletedPlans.last, await insert(plan) else { return }
        deletedPlans.removeAll { $0.id == plan.id }
        guard
            let calendarId = plan.targetCalendarId,
            writableCalendars.contains(where: { $0.id == calendarId })
        else { return }
        await exportPlan(
            plan,
            to: calendarId,
            failureMessage: "Restored locally; could not re-add linked calendar event."
        )
    }

    private func removeLinkedEvent(for plan: PlannedActivityBlock) async {
        guard let eventId = plan.calendarEventId else { return }
        do {
            try await source.deleteOwnedEvent(eventId: eventId, planId: plan.id)
        } catch {
            message = "Could not remove linked calendar event; removed local plan."
        }
    }

    private func exportPlan(
        _ plan: PlannedActivityBlock,
        to calendarId: String,
        failureMessage: String
    ) async {
        do {
            let eventId = try await source.saveOwnedEvent(for: plan, inCalendarId: calendarId)
            _ = await insert(plan.withCalendarLink(eventId: eventId, calendarId: calendarId))
            message = "Saved and added to your selected calendar."
        } catch {
            message = failureMessage
        }
    }

    private func updateOwnedPlan(_ updated: PlannedActivityBlock, successMessage: String) async {
        guard await insert(updated) else { return }
        guard updated.calendarEventId != nil else {
            message = successMessage
            return
        }
        do {
            try await source.updateOwnedEvent(for: updated)
            message = successMessage
        } catch {
            message = "Updated locally; linked calendar event could not be updated."
        }
    }

    @discardableResult
    func insert(_ plan: PlannedActivityBlock) async -> Bool {
        do {
            try await repository.insert(plan)
            await load()
            return true
        } catch ActivityPlanConflict.overlapsExistingPlan {
            message = "That time is occupied. Choose another slot or remove the conflicting plan."
        } catch {
            message = "Could not save the plan."
        }
        return false
    }
}
