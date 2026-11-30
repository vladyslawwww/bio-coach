import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func reconcileLinkedPlans(in availability: DateInterval?) async {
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
            message = "Could not refresh linked calendar events. Your saved plans are unchanged."
        }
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
                planID: plan.id
            )
            if lookup == .explicitlyDeleted {
                let detached = plan.withCalendarLink(eventId: nil, calendarId: nil)
                let skip = ActivityPlanChange(
                    planID: plan.id,
                    before: plan,
                    after: detached,
                    reason: Self.calendarDeletionSkipReason,
                    changedAt: Date()
                )
                _ = try await repository.apply(skip)
                storedPlans = storedPlans.map { $0.id == plan.id ? detached : $0 }
                overlapReasons[plan.id] = Self.calendarDeletionSkipReason
                message = overlapReasons[plan.id] ?? ""
                continue
            }
            guard
                case let .present(event) = lookup,
                event.startDate != plan.startDate || event.endDate != plan.endDate else { continue }
            let moved = plan.rescheduled(by: event.startDate.timeIntervalSince(plan.startDate))
            let updated = PlannedActivityBlock(
                id: moved.id,
                activityKind: moved.activityKind,
                startDate: event.startDate,
                endDate: event.endDate,
                calendarEventId: moved.calendarEventId,
                targetCalendarId: moved.targetCalendarId,
                reservationKey: moved.reservationKey,
                createdAt: moved.createdAt
            )
            try await repository.insert(updated)
            storedPlans = storedPlans.map { $0.id == plan.id ? updated : $0 }
            overlapReasons[plan.id] = "Updated to the time you chose in Calendar."
        }
        return storedPlans
    }

    private func reconcileConflicts(
        plans currentPlans: inout [PlannedActivityBlock],
        busy: [CalendarBusyWindow],
        availability: DateInterval
    ) async throws {
        for plan in currentPlans where plan.calendarEventId != nil {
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
            guard
                !prior.isEmpty,
                !conflictIDs.subtracting(prior).isEmpty,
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
}
