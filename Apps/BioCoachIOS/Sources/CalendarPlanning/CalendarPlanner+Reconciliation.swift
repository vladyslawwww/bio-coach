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

    private func reconcileEventMoves() async throws -> [PlannedActivityBlock] {
        var storedPlans = try await repository.fetchAll()
        for plan in storedPlans {
            guard
                let eventId = plan.calendarEventId,
                let calendarId = plan.targetCalendarId
            else { continue }
            let lookup = try await source.fetchLinkedEvent(
                eventId: eventId,
                calendarId: calendarId,
                planID: plan.id,
                planStartDate: plan.startDate,
                planEndDate: plan.endDate
            )
            switch lookup {
            case .explicitlyDeleted:
                try await recordDeletionSkip(plan)
                let detached = plan.withCalendarLink(eventId: nil, calendarId: nil)
                storedPlans = storedPlans.map { $0.id == plan.id ? detached : $0 }
            case let .located(window, resolvedEventId, resolvedCalendarId):
                guard
                    resolvedEventId != eventId || resolvedCalendarId != calendarId ||
                    window.startDate != plan.startDate || window.endDate != plan.endDate
                else { continue }
                let updated = try await saveLocatedEventLink(
                    plan,
                    window: window,
                    eventId: resolvedEventId,
                    calendarId: resolvedCalendarId
                )
                storedPlans = storedPlans.map { $0.id == plan.id ? updated : $0 }
            case .notFoundOnAccessibleCalendar:
                offerDeletionConfirmation(for: plan)
            case .calendarUnavailable, .indeterminate:
                continue
            }
        }
        return storedPlans
    }

    private func recordDeletionSkip(_ plan: PlannedActivityBlock) async throws {
        let detached = plan.withCalendarLink(eventId: nil, calendarId: nil)
        let skip = ActivityPlanChange(
            planID: plan.id,
            before: plan,
            after: detached,
            reason: Self.calendarDeletionSkipReason,
            changedAt: Date()
        )
        _ = try await repository.apply(skip)
        overlapReasons[plan.id] = Self.calendarDeletionSkipReason
    }

    private func saveLocatedEventLink(
        _ plan: PlannedActivityBlock,
        window: CalendarBusyWindow,
        eventId: String,
        calendarId: String
    ) async throws -> PlannedActivityBlock {
        let updated = PlannedActivityBlock(
            id: plan.id,
            activityKind: plan.activityKind,
            startDate: window.startDate,
            endDate: window.endDate,
            calendarEventId: eventId,
            targetCalendarId: calendarId,
            reservationKey: plan.reservationKey,
            createdAt: plan.createdAt
        )
        try await repository.insert(updated)
        overlapReasons[plan.id] = calendarId == plan.targetCalendarId
            ? "Updated to the time you chose in Calendar."
            : "Found this workout in another calendar and refreshed its link."
        return updated
    }

    private func reconcileConflicts(
        plans currentPlans: inout [PlannedActivityBlock],
        busy: [CalendarBusyWindow],
        availability: DateInterval
    ) async throws {
        for plan in currentPlans where
            plan.calendarEventId != nil && pendingDeletionConfirmation?.id != plan.id
        {
            let conflictIDs = Set(busy.filter {
                $0.id != plan.calendarEventId && $0.startDate < plan.endDate && $0.endDate > plan.startDate
            }.map(\.id))
            guard !conflictIDs.isEmpty else {
                conflictsByPlan[plan.id] = []
                overlappingPlanIDs.remove(plan.id)
                continue
            }
            overlappingPlanIDs.insert(plan.id)
            overlapReasons[plan.id] = "This workout overlaps a calendar event. Your moved time is preserved."
            let prior = conflictsByPlan[plan.id, default: []]
            conflictsByPlan[plan.id] = conflictIDs
            let shouldMoveMovementBreak = plan.activityKind == .walk || plan.activityKind == .standingBreak
            guard
                shouldMoveMovementBreak || (!prior.isEmpty && !conflictIDs.subtracting(prior).isEmpty),
                let next = nextPlanTime(
                    for: plan,
                    availability: availability,
                    busy: busy,
                    plans: currentPlans
                )
            else { continue }
            try await updateLinkedPlan(plan, to: next)
            currentPlans = currentPlans.map { $0.id == plan.id ? next : $0 }
            overlappingPlanIDs.remove(plan.id)
            overlapReasons[plan.id] = "Moved because a new calendar event conflicts with this workout."
            message = overlapReasons[plan.id] ?? ""
        }
    }

    private func nextPlanTime(
        for plan: PlannedActivityBlock,
        availability: DateInterval,
        busy: [CalendarBusyWindow],
        plans: [PlannedActivityBlock]
    ) -> PlannedActivityBlock? {
        let occupied = busy.filter { $0.id != plan.calendarEventId }
            .map { DateInterval(start: $0.startDate, end: $0.endDate) }
            + plans.filter { $0.id != plan.id }
            .map { DateInterval(start: $0.startDate, end: $0.endDate) }
        guard let slot = CalendarSlotFinder().find(
            in: availability,
            busy: occupied,
            duration: plan.endDate.timeIntervalSince(plan.startDate),
            buffer: 600
        ) else { return nil }
        return PlannedActivityBlock(
            id: plan.id,
            activityKind: plan.activityKind,
            startDate: slot.start,
            endDate: slot.end,
            calendarEventId: plan.calendarEventId,
            targetCalendarId: plan.targetCalendarId,
            reservationKey: plan.reservationKey,
            createdAt: plan.createdAt
        )
    }

    private func updateLinkedPlan(
        _ before: PlannedActivityBlock,
        to after: PlannedActivityBlock
    ) async throws {
        try await withRollback {
            try await source.updateOwnedEvent(for: after)
            try await repository.insert(after)
        } rollback: { [source] in
            try await source.updateOwnedEvent(for: before)
        }
    }

    func recoveryAlternatives(
        for plan: PlannedActivityBlock,
        availability: DateInterval,
        workouts: [WorkoutSession]
    ) -> [MissedSessionAlternative] {
        let busy = plans.filter { $0.id != plan.id }
            .map { DateInterval(start: $0.startDate, end: $0.endDate) }
        let wasSkipped = changes
            .contains { $0.planID == plan.id && $0.reason == Self.calendarDeletionSkipReason }
        let recoveryNow = wasSkipped ? max(Date(), plan.endDate) : Date()
        return MissedSessionAlternativePlanner().alternatives(
            for: plan,
            in: availability,
            busy: busy,
            now: recoveryNow,
            recordedWorkouts: workouts
        )
    }
}
