import Foundation
import SpindleAnalytics
import SpindleCoach
import SpindleDomain
import SpindleSync

extension SpindleAppToolExecutor {
    func readCalendarConflicts(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let now = health.now()
        let calendar = health.calendar
        async let permission = calendarSource.permissionStatus()
        async let savedPlans = currentPlans()
        async let calendarWindows = coachCalendarWindows(from: now)
        let (status, planResult, windowResult) = await (permission, savedPlans, calendarWindows)
        let plans = planResult ?? []
        let rawBusy = windowResult ?? []
        let available = status == .authorized && windowResult != nil && planResult != nil
        let iso = ISO8601DateFormatter()
        iso.timeZone = calendar.timeZone
        let includeAllDay = call.arguments["include_all_day"]?.boolValue == true
        var seen: Set<BusyIntervalKey> = []
        let busy = rawBusy.sorted { $0.startDate < $1.startDate }.filter {
            (includeAllDay || !$0.isAllDay) && seen.insert(BusyIntervalKey(window: $0)).inserted
        }
        let conflicts = plans.filter { $0.endDate > now }.compactMap { plan in
            encodeConflict(for: plan, busy: rawBusy, plans: plans, now: now, iso: iso)
        }
        let busySummary = summarizeBusyWindows(busy, using: iso)
        return BYOKToolExecutionOutcome(
            output: .object([
                "calendar_permission": .string(status.rawValue),
                "schedule_data_available": .bool(available),
                "timezone": .string(calendar.timeZone.identifier),
                "preferred_start_minute": .number(Double(CoachCalendarPreferences.trainingWindow.lowerBound)),
                "preferred_end_minute": .number(Double(CoachCalendarPreferences.trainingWindow.upperBound)),
                "conflicts": .array(conflicts),
                "possible_trip": TripDetector.trip(in: rawBusy, after: now).map {
                    .object([
                        "start": .string(iso.string(from: $0.start)),
                        "end": .string(iso.string(from: $0.end)),
                    ])
                } ?? .null,
                "busy_windows": .array(busySummary),
                "busy_windows_truncated": .bool(busy.count > busySummary.count),
                "suggested_free_slots": .array(available ?
                    suggestedFreeSlots(from: now, busy: rawBusy, plans: plans, iso: iso) : []),
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name,
                title: "Checked calendar",
                detail: "\(conflicts.count) conflict\(conflicts.count == 1 ? "" : "s")"
            )
        )
    }

    private func summarizeBusyWindows(
        _ busy: [CalendarBusyWindow], using iso: ISO8601DateFormatter
    ) -> [BYOKJSONValue] {
        busy.prefix(60).map { win in
            .object([
                "title": .string(win.title),
                "calendar_name": win.calendarName.map(BYOKJSONValue.string) ?? .null,
                "start": .string(iso.string(from: win.startDate)),
                "end": .string(iso.string(from: win.endDate)),
                "is_all_day": .bool(win.isAllDay),
            ])
        }
    }

    private func coachCalendarWindows(from start: Date) async -> [CalendarBusyWindow]? {
        guard
            await calendarSource.permissionStatus() == .authorized,
            let end = health.calendar.date(byAdding: .day, value: 7, to: start)
        else { return nil }
        do {
            let ids = try await Set(calendarSource.fetchCalendars().map(\.id))
            guard !ids.isEmpty else { return [] }
            if
                let source = calendarSource as? EventKitCalendarDataSource,
                UserDefaults.standard.bool(forKey: CoachCalendarPreferences.titlesKey), !reviewOnly
            {
                return try await source.fetchBusyWindows(
                    calendarIds: ids, startDate: start, endDate: end, includeTitles: true
                )
            }
            return try await calendarSource.fetchBusyWindows(calendarIds: ids, startDate: start, endDate: end)
        } catch { return nil }
    }

    private struct BusyIntervalKey: Hashable {
        let start: Date
        let end: Date
        let allDay: Bool

        init(window: CalendarBusyWindow) {
            start = window.startDate
            end = window.endDate
            allDay = window.isAllDay
        }
    }
}
