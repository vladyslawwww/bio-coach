import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachSync
import Foundation

extension BioCoachAppToolExecutor {
    func suggestedFreeSlots(
        from now: Date,
        busy: [CalendarBusyWindow],
        plans: [PlannedActivityBlock],
        iso: ISO8601DateFormatter
    ) -> [BYOKJSONValue] {
        let calendar = health.calendar
        let occupied = busy.filter { !$0.isAllDay }.map { DateInterval(start: $0.startDate, end: $0.endDate) }
            + plans.map { DateInterval(start: $0.startDate, end: $0.endDate) }
        let window = CoachCalendarPreferences.trainingWindow
        return (0 ..< 7).compactMap { offset in
            guard
                let day = calendar.date(byAdding: .day, value: offset, to: now),
                let opens = calendar.date(
                    bySettingHour: window.lowerBound / 60,
                    minute: window.lowerBound % 60,
                    second: 0,
                    of: day
                ),
                let closes = calendar.date(
                    bySettingHour: window.upperBound / 60,
                    minute: window.upperBound % 60,
                    second: 0,
                    of: day
                ),
                max(opens, now) < closes,
                let slot = CalendarSlotFinder().find(
                    in: DateInterval(start: max(opens, now), end: closes),
                    busy: occupied,
                    duration: 3600,
                    buffer: 900
                )
            else { return nil }
            return .object([
                "start": .string(iso.string(from: slot.start)),
                "end": .string(iso.string(from: slot.end)),
                "duration_minutes": .number(slot.duration / 60),
            ])
        }
    }

    func encodeConflict(
        for plan: PlannedActivityBlock,
        busy: [CalendarBusyWindow],
        plans: [PlannedActivityBlock],
        now: Date,
        iso: ISO8601DateFormatter
    ) -> BYOKJSONValue? {
        let hits = busy.filter { win in
            let owned = plan.calendarEventId != nil && win.id == plan.calendarEventId
            return !owned && !win.isAllDay && win.startDate < plan.endDate && win.endDate > plan.startDate
        }
        guard !hits.isEmpty else { return nil }
        let suggestion = suggestReplacementSlot(for: plan, busy: busy, plans: plans, now: now)
        return .object([
            "plan_id": .string(plan.id.uuidString),
            "kind": .string(plan.activityKind.rawValue),
            "start": .string(iso.string(from: plan.startDate)),
            "duration_minutes": .number(Double(plan.durationMinutes)),
            "conflicting_events": .array(hits.map { .string($0.title) }),
            "suggested_start": suggestion.map { .string(iso.string(from: $0.start)) } ?? .null,
        ])
    }

    func suggestReplacementSlot(
        for plan: PlannedActivityBlock,
        busy: [CalendarBusyWindow],
        plans: [PlannedActivityBlock],
        now: Date
    ) -> DateInterval? {
        let searchStart = max(now.addingTimeInterval(1800), plan.startDate)
        guard let horizon = health.calendar.date(byAdding: .day, value: 7, to: now) else { return nil }
        let searchEnd = min(horizon, searchStart.addingTimeInterval(36 * 3600))
        guard searchStart < searchEnd else { return nil }
        let busyIntervals = busy
            .filter { !$0.isAllDay && $0.id != plan.calendarEventId }
            .map { DateInterval(start: $0.startDate, end: $0.endDate) }
            + plans.filter { $0.id != plan.id }.map { DateInterval(start: $0.startDate, end: $0.endDate) }
        return CalendarSlotFinder().find(
            in: DateInterval(start: searchStart, end: searchEnd),
            busy: busyIntervals,
            duration: TimeInterval(plan.durationMinutes) * 60,
            buffer: 15 * 60
        )
    }
}
