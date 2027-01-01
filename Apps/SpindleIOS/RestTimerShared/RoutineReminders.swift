import Foundation
import SpindleDomain
import UserNotifications

/// Identifiers for weekly repeating reminders, one per weekday, so one finished day can be cleared alone.
enum RoutineReminders {
    private static let dismissedKey = "spindle.routine.dismissedSlots"

    static func prefix(for slot: RoutineSlot) -> String {
        "spindle.routine.\(slot.rawValue)"
    }

    static func identifier(for slot: RoutineSlot, weekday: Int) -> String {
        "\(prefix(for: slot)).\(weekday)"
    }

    static func identifiers(for slot: RoutineSlot) -> [String] {
        (1 ... 7).map { identifier(for: slot, weekday: $0) }
    }

    /// Slots whose Live Activity the user dismissed today, so the next sync does not bring them back.
    static func dismissedSlots(on date: Date, calendar: Calendar) -> Set<RoutineSlot> {
        let dayID = DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar)
        let saved = UserDefaults.standard.dictionary(forKey: dismissedKey) as? [String: String] ?? [:]
        return Set(RoutineSlot.allCases.filter { saved[$0.rawValue] == dayID })
    }

    static func dismiss(_ slot: RoutineSlot, on date: Date, calendar: Calendar) {
        setDismissedDay(DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar), for: slot)
        clear(slot, on: date, calendar: calendar)
    }

    static func undoDismissal(of slot: RoutineSlot) {
        setDismissedDay(nil, for: slot)
    }

    private static func setDismissedDay(_ dayID: String?, for slot: RoutineSlot) {
        var saved = UserDefaults.standard.dictionary(forKey: dismissedKey) ?? [:]
        saved[slot.rawValue] = dayID
        UserDefaults.standard.set(saved, forKey: dismissedKey)
    }

    static func trigger(
        _ reminder: WeeklyReminder, weekday: Int, hour: Int, calendar: Calendar
    ) -> UNCalendarNotificationTrigger {
        switch reminder {
        case .everyWeek:
            UNCalendarNotificationTrigger(
                dateMatching: DateComponents(hour: hour, minute: 0, weekday: weekday), repeats: true
            )
        case let .once(date):
            UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date),
                repeats: false
            )
        }
    }

    /// Puts back weekdays cleared earlier, for people who finish routines without opening the app.
    /// Copies a pending weekday, so nothing is added while reminders are off.
    static func restoreOtherDays(
        _ slot: RoutineSlot, pauses: [RoutinePause], on date: Date, calendar: Calendar
    ) async {
        let center = UNUserNotificationCenter.current()
        let ids = identifiers(for: slot)
        let pending = await center.pendingNotificationRequests().filter { ids.contains($0.identifier) }
        guard
            let template = pending.first,
            let hour = (template.trigger as? UNCalendarNotificationTrigger)?.dateComponents.hour
        else { return }
        let today = calendar.component(.weekday, from: date)
        for weekday in 1 ... 7 where weekday != today {
            let id = identifier(for: slot, weekday: weekday)
            guard
                !pending.contains(where: { $0.identifier == id }),
                let reminder = WeeklyReminder(
                    weekday: weekday, hour: hour, pauses: pauses, after: date, calendar: calendar
                )
            else { continue }
            do {
                try await center.add(UNNotificationRequest(
                    identifier: id,
                    content: template.content,
                    trigger: trigger(reminder, weekday: weekday, hour: hour, calendar: calendar)
                ))
            } catch {
                // The next foreground sync schedules every weekday again.
                return
            }
        }
    }

    /// Clears today's reminder for a finished slot. The next sync on another day restores it for next week.
    static func clear(_ slot: RoutineSlot, on date: Date, calendar: Calendar) {
        let id = identifier(for: slot, weekday: calendar.component(.weekday, from: date))
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}
