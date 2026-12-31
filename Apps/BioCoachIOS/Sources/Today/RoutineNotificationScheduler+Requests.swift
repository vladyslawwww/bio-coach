import BioCoachDomain
import Foundation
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

    /// Weekly requests for every weekday, leaving out today for slots that are already finished.
    static func routineRequests(
        config: DailyRoutineConfig,
        finishedSlots: Set<RoutineSlot>,
        now: Date,
        calendar: Calendar
    ) -> [UNNotificationRequest] {
        let today = calendar.component(.weekday, from: now)
        return slots.flatMap { slot, title in
            let hour = slot == .morning ? config.morningStartHour : config.eveningStartHour
            return (1 ... 7)
                .filter { $0 != today || !finishedSlots.contains(slot) }
                .map { pulse(slot, title: title, weekday: $0, hour: hour) }
        }
    }

    static func measurementRequest(
        config: DailyRoutineConfig,
        measurements: MeasurementCheckInSnapshot,
        now: Date,
        calendar: Calendar
    ) -> UNNotificationRequest? {
        guard let date = nextMeasurement(
            config: config, measurements: measurements, now: now, calendar: calendar
        ) else { return nil }
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return makeRequest(
            measurementID,
            category: measurementID,
            title: "Body measurement check-in",
            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        )
    }

    private static func pulse(
        _ slot: RoutineSlot, title: String, weekday: Int, hour: Int
    ) -> UNNotificationRequest {
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: DateComponents(hour: hour, minute: 0, weekday: weekday),
            repeats: true
        )
        return makeRequest(
            RoutineReminders.identifier(for: slot, weekday: weekday),
            category: RoutineReminders.prefix(for: slot),
            title: title,
            trigger: trigger
        )
    }

    private static func makeRequest(
        _ id: String, category: String, title: String, trigger: UNCalendarNotificationTrigger
    ) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = "Open BioCoach when you’re ready."
        content.categoryIdentifier = category
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }
}
