import BioCoachAnalytics
import BioCoachDomain
import Foundation

extension CalendarPlanner {
    func scheduleMovementBreaks(in workHours: DateInterval) async {
        await write(failureMessage: "Could not schedule movement breaks.") {
            try await planMovementBreaks(in: workHours)
        }
    }

    private func planMovementBreaks(in workHours: DateInterval) async throws -> String {
        guard workHours.start < workHours.end else {
            return "Choose valid work hours before scheduling movement breaks."
        }
        guard Calendar.current.isDate(workHours.start, inSameDayAs: workHours.end) else {
            return "Choose work hours within one day."
        }
        guard !selected.isEmpty else {
            return "Select an authorized calendar to check for meeting availability."
        }
        guard
            let calendarId = targetCalendarId,
            writableCalendars.contains(where: { $0.id == calendarId })
        else {
            return "Choose a writable calendar for the walk and standing break."
        }

        let dayID = DailyHealthSnapshot.dayIdentifier(for: workHours.start, calendar: .current)
        let keys = ["workday-movement|\(dayID)|walk", "workday-movement|\(dayID)|standing"]
        let storedPlans = try await repository.fetchAll()
        let existingKeys = Set(storedPlans.compactMap(\.reservationKey))
        guard !keys.allSatisfy(existingKeys.contains) else {
            return "Today's walk and standing break are already scheduled."
        }
        guard try await reserveMovementBreaks(
            in: workHours,
            calendarId: calendarId,
            keys: keys,
            storedPlans: storedPlans,
            existingKeys: existingKeys
        ) else {
            return "No workday window fits both a walk and a standing break."
        }
        return "Scheduled a walk and a separate standing break in your workday."
    }

    private func reserveMovementBreaks(
        in workHours: DateInterval,
        calendarId: String,
        keys: [String],
        storedPlans: [PlannedActivityBlock],
        existingKeys: Set<String>
    ) async throws -> Bool {
        let busyWindows = try await source.fetchBusyWindows(
            calendarIds: selected,
            startDate: workHours.start,
            endDate: workHours.end
        )
        let occupied = busyWindows.map { DateInterval(start: $0.startDate, end: $0.endDate) }
            + storedPlans.map { DateInterval(start: $0.startDate, end: $0.endDate) }
        guard let schedule = MovementBreakScheduler().schedule(in: workHours, busy: occupied)
        else { return false }
        let plans = movementPlans(
            for: schedule,
            keys: keys,
            calendarId: calendarId,
            createdAt: workHours.start
        )
        for plan in plans where !existingKeys.contains(plan.reservationKey ?? "") {
            try await saveLinkedMovementPlan(plan, to: calendarId)
        }
        return true
    }

    private func movementPlans(
        for schedule: MovementBreakSchedule,
        keys: [String],
        calendarId: String,
        createdAt: Date
    ) -> [PlannedActivityBlock] {
        [
            PlannedActivityBlock(
                activityKind: .walk,
                startDate: schedule.walk.start,
                endDate: schedule.walk.end,
                targetCalendarId: calendarId,
                reservationKey: keys[0],
                createdAt: createdAt
            ),
            PlannedActivityBlock(
                activityKind: .standingBreak,
                startDate: schedule.standing.start,
                endDate: schedule.standing.end,
                targetCalendarId: calendarId,
                reservationKey: keys[1],
                createdAt: createdAt
            ),
        ]
    }

    private func saveLinkedMovementPlan(_ plan: PlannedActivityBlock, to calendarId: String) async throws {
        let eventId = try await source.saveOwnedEvent(for: plan, inCalendarId: calendarId)
        let linked = plan.withCalendarLink(eventId: eventId, calendarId: calendarId)
        try await withRollback {
            try await repository.insert(linked)
        } rollback: { [source] in
            try await source.deleteOwnedEvent(eventId: eventId, planId: plan.id)
        }
    }
}
