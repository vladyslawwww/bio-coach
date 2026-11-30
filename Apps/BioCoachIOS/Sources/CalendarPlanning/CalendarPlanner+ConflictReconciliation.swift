import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func reconcileConflicts(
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

    func nextPlanTime(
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

    func updateLinkedPlan(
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
