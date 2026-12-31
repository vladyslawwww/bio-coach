import BioCoachDomain
import Foundation
import UserNotifications

/// Identifiers for weekly repeating reminders, one per weekday, so one finished day can be cleared alone.
enum RoutineReminders {
    static func prefix(for slot: RoutineSlot) -> String {
        "biocoach.routine.\(slot.rawValue)"
    }

    static func identifier(for slot: RoutineSlot, weekday: Int) -> String {
        "\(prefix(for: slot)).\(weekday)"
    }

    static func identifiers(for slot: RoutineSlot) -> [String] {
        (1 ... 7).map { identifier(for: slot, weekday: $0) }
    }

    /// Clears today's reminder for a finished slot. The next sync on another day restores it for next week.
    static func clear(_ slot: RoutineSlot, on date: Date, calendar: Calendar) {
        let id = identifier(for: slot, weekday: calendar.component(.weekday, from: date))
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}
