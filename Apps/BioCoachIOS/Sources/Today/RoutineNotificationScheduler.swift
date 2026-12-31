import ActivityKit
import BioCoachDomain
import Foundation
import UserNotifications

@MainActor
enum RoutineNotificationScheduler {
    static let enabledKey = "biocoach.routine.notifications"
    static let routeKey = "biocoach.routine.notificationRoute"
    static let slots: [(slot: RoutineSlot, title: String)] = [
        (.morning, "Morning routine"), (.evening, "Evening routine"),
    ]
    static let measurementID = "biocoach.routine.measurement"
    private static let identifiers = slots
        .flatMap { RoutineReminders.identifiers(for: $0.slot) } + [measurementID]

    static func setEnabled(_ enabled: Bool, requestPermission: Bool = true) async -> Bool {
        do {
            if enabled, try await !hasPermission(requesting: requestPermission) {
                return false
            }
        } catch { return false }
        UserDefaults.standard.set(enabled, forKey: enabledKey)
        if enabled {
            slots.forEach { RoutineReminders.undoDismissal(of: $0.slot) }
        } else {
            await clearAll()
        }
        return true
    }

    private static func clearAll() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
        for activity in Activity<RoutineActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private static func hasPermission(requesting: Bool) async throws -> Bool {
        let center = UNUserNotificationCenter.current()
        if requesting {
            return try await center.requestAuthorization(options: [.alert, .sound])
        }
        let status = await center.notificationSettings().authorizationStatus
        return [.authorized, .provisional, .ephemeral].contains(status)
    }

    static func sync(
        config: DailyRoutineConfig,
        measurements: MeasurementCheckInSnapshot,
        finishedSlots: Set<RoutineSlot>,
        now: Date,
        calendar: Calendar
    ) async {
        let center = UNUserNotificationCenter.current()
        guard UserDefaults.standard.bool(forKey: enabledKey) else { return }
        await registerCategories()
        do {
            for request in routineRequests(
                config: config,
                finishedSlots: finishedSlots.union(RoutineReminders.dismissedSlots(
                    on: now,
                    calendar: calendar
                )),
                now: now,
                calendar: calendar
            ) {
                guard !Task.isCancelled, UserDefaults.standard.bool(forKey: enabledKey) else { return }
                try await center.add(request)
            }
            for slot in finishedSlots.union(RoutineReminders.dismissedSlots(on: now, calendar: calendar)) {
                RoutineReminders.clear(slot, on: now, calendar: calendar)
            }
            if let request = measurementRequest(
                config: config, measurements: measurements, now: now, calendar: calendar
            ) {
                try await center.add(request)
            } else {
                center.removePendingNotificationRequests(withIdentifiers: [measurementID])
            }
        } catch {
            // Foreground sync retries transient scheduling failures.
            return
        }
    }
}
