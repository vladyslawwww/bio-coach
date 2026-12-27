import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func reconcileLinkedPlans(in availability: DateInterval?) async {
        clearDeletionConfirmation()
        do {
            var currentPlans = try await reconcileEventMoves()
            guard let availability, !selected.isEmpty else {
                try await reloadPlans()
                return
            }
            let busy = try await source.fetchBusyWindows(
                calendarIds: selected,
                startDate: availability.start,
                endDate: availability.end
            )
            try await reconcileConflicts(
                plans: &currentPlans,
                busy: busy,
                availability: availability
            )
            try await reloadPlans()
        } catch {
            clearDeletionConfirmation()
            message = "Could not refresh linked calendar events. Your saved plans are unchanged."
        }
    }

    func confirmExternalDeletion(_ plan: PlannedActivityBlock) async {
        clearDeletionConfirmation()
        await write(failureMessage: "Could not confirm the Calendar change.") {
            try await requireCurrent(plan)
            guard let eventId = plan.calendarEventId, let calendarId = plan.targetCalendarId else {
                throw WriteError.stalePlan
            }
            let lookup = try await source.fetchLinkedEvent(
                eventId: eventId,
                calendarId: calendarId,
                planID: plan.id,
                planStartDate: plan.startDate,
                planEndDate: plan.endDate
            )
            switch lookup {
            case .explicitlyDeleted, .notFoundOnAccessibleCalendar:
                try await recordDeletionSkip(plan)
                return "Recorded this workout as skipped. Choose a recovery option or keep it local."
            case let .located(window, resolvedEventId, resolvedCalendarId):
                _ = try await saveLocatedEventLink(
                    plan,
                    window: window,
                    eventId: resolvedEventId,
                    calendarId: resolvedCalendarId
                )
                return "Found the linked workout. Its saved calendar link is current."
            case .calendarUnavailable:
                return "The linked calendar is unavailable. Your plan was kept."
            case .indeterminate:
                return "The linked workout could not be verified. Your plan was kept."
            }
        }
    }

    func keepUnresolvedCalendarPlan() {
        guard pendingDeletionConfirmation != nil else { return }
        clearDeletionConfirmation()
        message = "Kept the plan. Connect later to check Calendar again."
    }

    func findAlternative(for plan: PlannedActivityBlock, in availability: DateInterval) async {
        do {
            let storedPlans = try await repository.fetchAll()
            guard storedPlans.first(where: { $0.id == plan.id }) == plan else {
                throw WriteError.stalePlan
            }
            guard !selected.isEmpty else {
                message = "Select a calendar to find an alternative that avoids meetings."
                return
            }
            let busy = try await source.fetchBusyWindows(
                calendarIds: selected,
                startDate: availability.start,
                endDate: availability.end
            )
            guard let next = nextPlanTime(for: plan, availability: availability, busy: busy, plans: plans)
            else {
                message = "No alternative fits your selected availability. Your moved workout stays as it is."
                return
            }
            try await updateLinkedPlan(plan, to: next)
            overlappingPlanIDs.remove(plan.id)
            overlapReasons[plan.id] = "Moved to an available time in your selected window."
            message = overlapReasons[plan.id] ?? ""
            try await reloadPlans()
        } catch {
            message = "Could not move the linked workout. Review the current plan and try again."
        }
    }
}
