import Foundation
import SpindleDomain
import UserNotifications

extension RoutineNotificationScheduler {
    static func registerCategories() async {
        let center = UNUserNotificationCenter.current()
        var categories = await center.notificationCategories()
        for id in slots.map({ RoutineReminders.prefix(for: $0.slot) }) + [measurementID] {
            let action = UNNotificationAction(identifier: id, title: "Open Check-In", options: .foreground)
            categories.insert(UNNotificationCategory(
                identifier: id, actions: [action], intentIdentifiers: []
            ))
        }
        center.setNotificationCategories(categories)
    }

    static func destination(for identifier: String) -> String? {
        if identifier == measurementID {
            return "measurements"
        }
        return slots.first { RoutineReminders.identifiers(for: $0.slot).contains(identifier) }?.slot.rawValue
    }

    /// One request per weekday, leaving out paused days, and today for slots that are already finished.
    static func routineRequests(
        _ plan: RoutineReminderPlan,
        finishedSlots: Set<RoutineSlot>,
        now: Date,
        calendar: Calendar
    ) -> [UNNotificationRequest] {
        let today = calendar.component(.weekday, from: now)
        return slots.flatMap { slot, title in
            let hour = slot == .morning ? plan.config.morningStartHour : plan.config.eveningStartHour
            return (1 ... 7)
                .filter { $0 != today || !finishedSlots.contains(slot) }
                .compactMap { weekday in
                    WeeklyReminder(
                        weekday: weekday, hour: hour, pauses: plan.pauses, after: now, calendar: calendar
                    ).map { reminder in
                        makeRequest(
                            RoutineReminders.identifier(for: slot, weekday: weekday),
                            category: RoutineReminders.prefix(for: slot),
                            title: title,
                            trigger: trigger(reminder, weekday: weekday, hour: hour, calendar: calendar)
                        )
                    }
                }
        }
    }

    static func measurementRequest(
        _ plan: RoutineReminderPlan,
        now: Date,
        calendar: Calendar
    ) -> UNNotificationRequest? {
        guard let date = nextMeasurement(plan, now: now, calendar: calendar) else { return nil }
        return makeRequest(
            measurementID,
            category: measurementID,
            title: "Body measurement check-in",
            trigger: trigger(on: date, calendar: calendar)
        )
    }

    private static func trigger(
        _ reminder: WeeklyReminder, weekday: Int, hour: Int, calendar: Calendar
    ) -> UNCalendarNotificationTrigger {
        switch reminder {
        case .everyWeek:
            UNCalendarNotificationTrigger(
                dateMatching: DateComponents(hour: hour, minute: 0, weekday: weekday),
                repeats: true
            )
        case let .once(date): trigger(on: date, calendar: calendar)
        }
    }

    private static func trigger(on date: Date, calendar: Calendar) -> UNCalendarNotificationTrigger {
        UNCalendarNotificationTrigger(
            dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date),
            repeats: false
        )
    }

    private static func makeRequest(
        _ id: String, category: String, title: String, trigger: UNCalendarNotificationTrigger
    ) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = "Open Spindle when you’re ready."
        content.categoryIdentifier = category
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }
}
