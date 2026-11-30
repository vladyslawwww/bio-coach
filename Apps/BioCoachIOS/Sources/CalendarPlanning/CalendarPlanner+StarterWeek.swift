import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    @MainActor
    private final class ReservationContext {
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

    private struct SessionReservation {
        let session: StarterWeekSession
        let week: StarterWeek
        let calendarId: String
        let now: Date
        let calendar: Calendar
    }

    var canUndoStarterWeek: Bool {
        guard let starterWeek else { return false }
        let keys = Set(starterWeek.sessions.map { reservationKey(for: $0, in: starterWeek) })
        return plans.contains { plan in
            guard let key = plan.reservationKey else { return false }
            return keys.contains(key) && plan.calendarEventId != nil
        }
    }

    var canRetryStarterWeek: Bool {
        guard
            let starterWeek, let targetCalendarId,
            writableCalendars.contains(where: { $0.id == targetCalendarId }) else { return false }
        let linkedKeys = Set(plans.compactMap { plan -> String? in
            guard plan.calendarEventId != nil, plan.targetCalendarId == targetCalendarId else { return nil }
            return plan.reservationKey
        })
        return starterWeek.sessions.contains { session in
            !linkedKeys.contains(reservationKey(for: session, in: starterWeek))
        }
    }

    func reserveStarterWeek(_ week: StarterWeek, in calendarId: String, now: Date = Date()) async {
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

    private func plan(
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

    func undoStarterWeek(_ week: StarterWeek) async {
        await write(failureMessage: "Could not undo the starter-week reservations.") {
            let keys = Set(week.sessions.map { reservationKey(for: $0, in: week) })
            let reservations = try await repository.fetchAll().filter {
                guard let key = $0.reservationKey else { return false }
                return keys.contains(key) && $0.calendarEventId != nil
            }
            for plan in reservations {
                try await requireCurrent(plan)
                try await repository.delete(id: plan.id)
                if let eventId = plan.calendarEventId {
                    try await withRollback {
                        try await source.deleteOwnedEvent(eventId: eventId, planId: plan.id)
                    } rollback: { [repository] in
                        try await repository.insert(plan)
                    }
                }
            }
            return "Undid the starter-week calendar reservations."
        }
    }

    private func reservationKey(for session: StarterWeekSession, in week: StarterWeek) -> String {
        [
            "starter-week",
            week.reservationID?.uuidString ?? week.label,
            String(session.id),
            session.dayLabel,
            session.focus,
            session.exerciseName,
            String(session.target.sets),
            String(session.target.reps),
            session.target.loadKg.map { String($0) } ?? "unspecified-load",
        ].joined(separator: "|")
    }

    private func availableSlot(
        for dayLabel: String,
        now: Date,
        calendar: Calendar,
        busy: [DateInterval]
    ) -> DateInterval? {
        guard let dayNumber = weekdayNumber(for: dayLabel) else { return nil }
        let today = calendar.startOfDay(for: now)
        let currentDay = calendar.component(.weekday, from: today)
        let offset = (dayNumber - currentDay + 7) % 7
        guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
        var open = calendar.date(bySettingHour: 6, minute: 0, second: 0, of: day) ?? day
        let close = calendar.date(bySettingHour: 22, minute: 0, second: 0, of: day) ?? day
        if open < now {
            let minutes = ceil(now.timeIntervalSince(open) / 900)
            open = open.addingTimeInterval(minutes * 900)
        }
        if open >= close {
            return nil
        }
        let end = calendar.date(bySettingHour: 22, minute: 0, second: 0, of: day) ?? day
        let dayBusy = busy.filter { $0.start < end && $0.end > open }
        return CalendarSlotFinder().find(
            in: DateInterval(start: open, end: end),
            busy: dayBusy,
            duration: 3600,
            buffer: 600
        )
    }

    private func weekdayNumber(for dayLabel: String) -> Int? {
        [
            "sunday": 1,
            "monday": 2,
            "tuesday": 3,
            "wednesday": 4,
            "thursday": 5,
            "friday": 6,
            "saturday": 7,
        ][dayLabel.lowercased()]
    }
}
