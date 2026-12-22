import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func plan(
        for reservation: SessionReservation,
        existing: PlannedActivityBlock?,
        key: String,
        context: ReservationContext
    ) async -> PlannedActivityBlock? {
        if let existing {
            return existing
        }
        guard let slot = availableSlot(
            for: reservation.session.dayLabel,
            now: reservation.now,
            calendar: reservation.calendar,
            busy: context.occupied
        ) else {
            context.unavailable += 1
            return nil
        }
        let plan = PlannedActivityBlock(
            activityKind: slot.duration == 900 ? .minimumViableSession : .gym,
            startDate: slot.start,
            endDate: slot.end,
            targetCalendarId: reservation.calendarId,
            reservationKey: key,
            createdAt: reservation.now
        )
        do {
            try await repository.insert(plan)
            context.storedPlans.append(plan)
            context.occupied.append(DateInterval(start: plan.startDate, end: plan.endDate))
            return plan
        } catch {
            context.failed += 1
            return nil
        }
    }
}
