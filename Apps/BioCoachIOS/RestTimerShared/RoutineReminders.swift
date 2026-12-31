import BioCoachDomain
import Foundation
import UserNotifications

/// Identifiers for weekly repeating reminders, one per weekday, so one finished day can be cleared alone.
enum RoutineReminders {
    private static let dismissedKey = "biocoach.routine.dismissedSlots"

    static func prefix(for slot: RoutineSlot) -> String {
        "biocoach.routine.\(slot.rawValue)"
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

    /// Clears today's reminder for a finished slot. The next sync on another day restores it for next week.
    static func clear(_ slot: RoutineSlot, on date: Date, calendar: Calendar) {
        let id = identifier(for: slot, weekday: calendar.component(.weekday, from: date))
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}
