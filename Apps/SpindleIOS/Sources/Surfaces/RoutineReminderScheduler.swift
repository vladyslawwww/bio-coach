import ActivityKit
import Foundation
import SpindleDomain
import UserNotifications

@MainActor
enum RoutineReminderScheduler {
    static let enabledKey = "spindle.routine.notifications"
    static let measurementID = "spindle.routine.measurement"
    static let slots: [RoutineSlot] = [.morning, .evening]
    static var identifiers: [String] {
        let ids = slots.flatMap(RoutineReminders.identifiers) + [measurementID]
        return ids + ids.map(SpindleNotification.laterID)
    }

    static func setEnabled(_ enabled: Bool, requestPermission: Bool = true) async -> Bool {
        do {
            if enabled, try await !hasPermission(requesting: requestPermission) {
                return false
            }
        } catch { return false }
        UserDefaults.standard.set(enabled, forKey: enabledKey)
        if enabled {
            slots.forEach(RoutineReminders.undoDismissal)
        } else {
            await clearAll()
        }
        return true
    }

    static func clearAll() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
        await RoutineLockScreen.end()
    }

    private static func hasPermission(requesting: Bool) async throws -> Bool {
        if requesting {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [
                .alert,
                .sound,
            ])
        }
        return await SpindleNotification.isAllowed
    }

    static func sync(_ plan: RoutineReminderPlan, now: Date, calendar: Calendar) async {
        let center = UNUserNotificationCenter.current()
        guard UserDefaults.standard.bool(forKey: enabledKey) else { return }
        await SpindleNotification.registerCategories(finishing: plan.today + plan.everyDay)
        let doneToday = plan.finishedSlots.union(RoutineReminders.dismissedSlots(on: now, calendar: calendar))
        do {
            for (id, request) in requests(plan, finishedSlots: doneToday, now: now, calendar: calendar) {
                guard !Task.isCancelled, UserDefaults.standard.bool(forKey: enabledKey) else { return }
                if let request {
                    try await center.add(request)
                } else {
                    center.removePendingNotificationRequests(withIdentifiers: [id])
                }
            }
            await clearPutOff(plan, now: now, calendar: calendar)
            for slot in doneToday {
                RoutineReminders.clear(slot, on: now, calendar: calendar)
            }
        } catch {
            // The next sync retries transient scheduling failures.
            return
        }
    }
}
