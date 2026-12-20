import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    @MainActor
    final class ReservationContext {
        var storedPlans: [PlannedActivityBlock]
        var occupied: [DateInterval]
        var reserved = 0
        var unavailable = 0
        var failed = 0

        init(storedPlans: [PlannedActivityBlock], occupied: [DateInterval]) {
            self.storedPlans = storedPlans
            self.occupied = occupied
        }

        var summary: String {
            if unavailable == 0, failed == 0 {
                return "Reserved \(reserved) starter-week entries on your calendar."
            }
            let dayLabel = unavailable == 1 ? "scheduled day had" : "scheduled days had"
            let retryLabel = failed == 1 ? "entry needs" : "entries need"
            return "Reserved \(reserved) starter-week entries. \(unavailable) \(dayLabel) no available time "
                + "and \(failed) \(retryLabel) retry."
        }
    }

    struct SessionReservation {
        let session: StarterWeekSession
        let week: StarterWeek
        let calendarId: String
        let now: Date
        let calendar: Calendar
    }

    func reserveStarterWeek(
        _ week: StarterWeek,
        in calendarId: String,
        now referenceDate: Date? = nil
    ) async {
        let now = referenceDate ?? now()
        await write(failureMessage: "Could not reserve the starter week.") {
            guard writableCalendars.contains(where: { $0.id == calendarId }) else {
                throw CalendarSyncError.calendarNotFound
            }
            let calendar = Calendar.current
            let context = try await reservationContext(calendarId: calendarId, now: now, calendar: calendar)
            for session in week.sessions {
                await reserve(SessionReservation(
                    session: session,
                    week: week,
                    calendarId: calendarId,
                    now: now,
                    calendar: calendar
                ), context: context)
            }
            try await reloadPlans()
            return context.summary
        }
    }

    private func reservationContext(
        calendarId: String,
        now: Date,
        calendar: Calendar
    ) async throws -> ReservationContext {
        let dayStart = calendar.startOfDay(for: now)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: dayStart) ?? now
        let busy = try await source.fetchBusyWindows(
            calendarIds: [calendarId],
            startDate: dayStart,
            endDate: weekEnd
        )
        let storedPlans = try await repository.fetchAll()
        let occupied = busy.map { DateInterval(start: $0.startDate, end: $0.endDate) }
            + storedPlans.map { DateInterval(start: $0.startDate, end: $0.endDate) }
        return ReservationContext(storedPlans: storedPlans, occupied: occupied)
    }

    private func reserve(
        _ reservation: SessionReservation,
        context: ReservationContext
    ) async {
        let key = reservationKey(for: reservation.session, in: reservation.week)
        let existing = context.storedPlans.first { $0.reservationKey == key }
        if let existing, existing.calendarEventId != nil {
            context.reserved += 1
            return
        }
        if let existing, existing.targetCalendarId != reservation.calendarId {
            context.unavailable += 1
            return
        }

        guard let plan = await plan(for: reservation, existing: existing, key: key, context: context) else {
            return
        }

        do {
            let eventId = try await source.saveOwnedEvent(for: plan, inCalendarId: reservation.calendarId)
            let linked = plan.withCalendarLink(eventId: eventId, calendarId: reservation.calendarId)
            try await withRollback {
                try await repository.insert(linked)
            } rollback: { [source] in
                try await source.deleteOwnedEvent(eventId: eventId, planId: plan.id)
            }
            context.reserved += 1
        } catch {
            context.failed += 1
        }
    }
}
