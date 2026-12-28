import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func readCalendarConflicts() async -> BYOKToolExecutionOutcome {
        let now = Date()
        let status = await calendarSource.permissionStatus()
        let plans = await loadPlansSafe().filter { $0.endDate > now }
        let busy = await loadCalendarBusyWindowsSafe(from: now, days: 7)
        let iso = ISO8601DateFormatter()

        let conflicts = plans.compactMap { plan in
            encodeConflict(for: plan, busy: busy, now: now, iso: iso)
        }
        let busySummary: [BYOKJSONValue] = busy.prefix(25).map { win in
            .object([
                "title": .string(win.title),
                "start": .string(iso.string(from: win.startDate)),
                "end": .string(iso.string(from: win.endDate)),
            ])
        }
        return BYOKToolExecutionOutcome(
            output: .object([
                "calendar_permission": .string(status.rawValue),
                "conflicts": .array(conflicts),
                "busy_windows": .array(busySummary),
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: "get_calendar_conflicts",
                title: "Checked calendar",
                detail: "\(conflicts.count) conflict\(conflicts.count == 1 ? "" : "s")"
            )
        )
    }

    private func encodeConflict(
        for plan: PlannedActivityBlock,
        busy: [CalendarBusyWindow],
        now: Date,
        iso: ISO8601DateFormatter
    ) -> BYOKJSONValue? {
        let hits = busy.filter { win in
            let owned = plan.calendarEventId != nil && win.id == plan.calendarEventId
            return !owned && !win.isAllDay && win.startDate < plan.endDate && win.endDate > plan.startDate
        }
        guard !hits.isEmpty else { return nil }
        let suggestion = suggestReplacementSlot(for: plan, busy: busy, now: now)
        return .object([
            "plan_id": .string(plan.id.uuidString),
            "kind": .string(plan.activityKind.rawValue),
            "start": .string(iso.string(from: plan.startDate)),
            "duration_minutes": .number(Double(plan.durationMinutes)),
            "conflicting_events": .array(hits.map { .string($0.title) }),
            "suggested_start": suggestion.map { .string(iso.string(from: $0.start)) } ?? .null,
        ])
    }

    private func suggestReplacementSlot(
        for plan: PlannedActivityBlock,
        busy: [CalendarBusyWindow],
        now: Date
    ) -> DateInterval? {
        let searchStart = max(now.addingTimeInterval(1800), plan.startDate)
        let searchEnd = searchStart.addingTimeInterval(36 * 3600)
        let busyIntervals = busy
            .filter { !$0.isAllDay && $0.id != plan.calendarEventId }
            .map { DateInterval(start: $0.startDate, end: $0.endDate) }
        return CalendarSlotFinder().find(
            in: DateInterval(start: searchStart, end: searchEnd),
            busy: busyIntervals,
            duration: TimeInterval(plan.durationMinutes) * 60,
            buffer: 15 * 60
        )
    }
}
