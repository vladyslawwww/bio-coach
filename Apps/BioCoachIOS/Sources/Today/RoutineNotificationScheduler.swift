import ActivityKit
import BioCoachDomain
import Foundation
import UserNotifications

@MainActor
enum RoutineNotificationScheduler {
    static let enabledKey = "biocoach.routine.notifications"
    static let routeKey = "biocoach.routine.notificationRoute"
    private static let morningID = "biocoach.routine.morning"
    private static let eveningID = "biocoach.routine.evening"
    private static let measurementID = "biocoach.routine.measurement"
    private static let identifiers = [morningID, eveningID, measurementID]

    static func setEnabled(_ enabled: Bool, requestPermission: Bool = true) async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            if enabled {
                if requestPermission {
                    guard try await center.requestAuthorization(options: [.alert, .sound])
                    else { return false }
                } else {
                    let settings = await center.notificationSettings()
                    guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
                    else { return false }
                }
            }
            UserDefaults.standard.set(enabled, forKey: enabledKey)
            if !enabled {
                center.removePendingNotificationRequests(withIdentifiers: identifiers)
                center.removeDeliveredNotifications(withIdentifiers: identifiers)
                for activity in Activity<RoutineActivityAttributes>.activities {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
            return true
        } catch { return false }
    }

    static func registerCategories() async {
        let center = UNUserNotificationCenter.current()
        var categories = await center.notificationCategories()
        for id in identifiers {
            let action = UNNotificationAction(identifier: id, title: "Open Check-In", options: .foreground)
            categories.insert(UNNotificationCategory(
                identifier: id, actions: [action], intentIdentifiers: []
            ))
        }
        center.setNotificationCategories(categories)
    }

    static func destination(for identifier: String) -> String? {
        switch identifier {
        case morningID: RoutineSlot.morning.rawValue
        case eveningID: RoutineSlot.evening.rawValue
        case measurementID: "measurements"
        default: nil
        }
    }

    static func sync(
        config: DailyRoutineConfig,
        measurements: MeasurementCheckInSnapshot,
        now: Date,
        calendar: Calendar
    ) async {
        let center = UNUserNotificationCenter.current()
        guard UserDefaults.standard.bool(forKey: enabledKey) else { return }
        await registerCategories()
        do {
            try await center.add(pulse(morningID, title: "Morning routine", hour: config.morningStartHour))
            try await center.add(pulse(eveningID, title: "Evening routine", hour: config.eveningStartHour))
            if let date = nextMeasurement(
                config: config,
                measurements: measurements,
                now: now,
                calendar: calendar
            ) {
                let trigger = UNCalendarNotificationTrigger(
                    dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date),
                    repeats: false
                )
                try await center.add(makeRequest(
                    measurementID,
                    title: "Body measurement check-in",
                    trigger: trigger
                ))
            } else {
                center.removePendingNotificationRequests(withIdentifiers: [measurementID])
            }
        } catch {
            // Foreground sync retries transient scheduling failures.
            return
        }
    }

    private static func pulse(_ id: String, title: String, hour: Int) -> UNNotificationRequest {
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: DateComponents(hour: hour, minute: 0),
            repeats: true
        )
        return makeRequest(id, title: title, trigger: trigger)
    }

    private static func makeRequest(
        _ id: String, title: String, trigger: UNCalendarNotificationTrigger
    ) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = "Open BioCoach when you’re ready."
        content.categoryIdentifier = id
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }
}
