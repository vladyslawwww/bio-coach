import Foundation
import SpindleDomain
import UserNotifications

/// Identifiers for weekly repeating reminders, one per weekday, so one finished day can be cleared alone.
enum RoutineReminders {
    private static let dismissedKey = "spindle.routine.dismissedSlots"

    static func identifier(for slot: RoutineSlot, weekday: Int) -> String {
        "spindle.routine.\(slot.rawValue).\(weekday)"
    }

    static func identifiers(for slot: RoutineSlot) -> [String] {
        (1 ... 7).map { identifier(for: slot, weekday: $0) }
    }

    /// Parts of the day the user hid today, so the next sync does not remind about them.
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

    /// Clears today's reminder for a finished part of the day. The next sync on another day restores it.
    static func clear(_ slot: RoutineSlot, on date: Date, calendar: Calendar) {
        let id = identifier(for: slot, weekday: calendar.component(.weekday, from: date))
        let ids = [id, SpindleNotification.laterID(id)]
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}
