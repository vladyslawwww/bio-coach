import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func reconcileEventMoves() async throws -> [PlannedActivityBlock] {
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

    func recordDeletionSkip(_ plan: PlannedActivityBlock) async throws {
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

    func saveLocatedEventLink(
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
}
