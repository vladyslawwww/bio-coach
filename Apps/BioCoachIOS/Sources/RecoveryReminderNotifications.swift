import BioCoachDomain
import Foundation
import UserNotifications

private let recoveryReminderContextKey = "recoveryContext"

extension Notification.Name {
    static let bioCoachRecoveryReminderOpened = Self("bioCoachRecoveryReminderOpened")
}

@MainActor
final class RecoveryReminderNotificationController: NSObject, UNUserNotificationCenterDelegate {
    static let shared = RecoveryReminderNotificationController()

    static let requestIdentifier = "biocoach.recovery.same-day"
    static let discreetPreviewPreferenceKey = "biocoach.recovery.discreetPreview"
    private static let categoryIdentifier = "biocoach.recovery"
    private static let openActionIdentifier = "biocoach.recovery.open-today"
    private static let snoozeActionIdentifier = "biocoach.recovery.snooze"

    private let center = UNUserNotificationCenter.current()

    func install() {
        let category = UNNotificationCategory(
            identifier: Self.categoryIdentifier,
            actions: [
                UNNotificationAction(
                    identifier: Self.openActionIdentifier,
                    title: "Open Today",
                    options: [.foreground]
                ),
                UNNotificationAction(
                    identifier: Self.snoozeActionIdentifier,
                    title: "Snooze 30 minutes",
                    options: []
                ),
            ],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
        center.delegate = self
    }

    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound])
    }

    @discardableResult
    func reconcile(
        actions: [RecoveryReminderAction],
        now: Date,
        quietHours: RecoveryQuietHours?,
        snoozedUntil: Date?,
        calendar: Calendar,
        followUp: Bool = false
    ) async throws -> RecoveryReminderSchedule? {
        install()
        let settings = await center.notificationSettings()
        guard
            settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional,
            let schedule = RecoveryReminderPolicy.schedule(
                actions: actions,
                now: now,
                quietHours: quietHours,
                snoozedUntil: snoozedUntil,
                calendar: calendar,
                followUp: followUp
            )
        else {
            await cancel()
            return nil
        }

        let content = UNMutableNotificationContent()
        let discreetPreview = UserDefaults.standard.bool(forKey: Self.discreetPreviewPreferenceKey)
        let preview = RecoveryReminderPreview(
            actionCount: schedule.actionIDs.count,
            discreet: discreetPreview
        )
        content.title = preview.title
        content.body = preview.body
        content.categoryIdentifier = Self.categoryIdentifier
        content.threadIdentifier = Self.requestIdentifier
        content.userInfo[recoveryReminderContextKey] = try encodedContext(
            actions: actions,
            quietHours: quietHours,
            discreetPreview: discreetPreview,
            followUp: schedule.isFollowUp
        )
        let fireDate = max(schedule.fireDate, now.addingTimeInterval(1))
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(
            identifier: Self.requestIdentifier,
            content: content,
            trigger: trigger
        )
        try await center.add(request)
        return schedule
    }

    func cancel() async {
        center.removePendingNotificationRequests(withIdentifiers: [Self.requestIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.requestIdentifier])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier = response.actionIdentifier
        let context = response.notification.request.content.userInfo[recoveryReminderContextKey] as? String
        Task { @MainActor in
            if identifier == Self.snoozeActionIdentifier, let context {
                await Self.shared.snooze(context: context)
            } else {
                NotificationCenter.default.post(name: .bioCoachRecoveryReminderOpened, object: nil)
            }
        }
        completionHandler()
    }

    private func snooze(context: String) async {
        guard let data = Data(base64Encoded: context) else { return }
        let decoded: RecoveryReminderDeliveryContext
        do {
            decoded = try JSONDecoder().decode(RecoveryReminderDeliveryContext.self, from: data)
        } catch {
            return
        }
        let now = Date()
        do {
            _ = try await reconcile(
                actions: decoded.actions,
                now: now,
                quietHours: decoded.quietHours,
                snoozedUntil: now.addingTimeInterval(30 * 60),
                calendar: .current,
                followUp: decoded.followUp
            )
        } catch {
            return
        }
    }

    private func encodedContext(
        actions: [RecoveryReminderAction],
        quietHours: RecoveryQuietHours?,
        discreetPreview: Bool,
        followUp: Bool
    ) throws -> String {
        let context = RecoveryReminderDeliveryContext(
            actions: actions,
            quietHours: quietHours,
            followUp: followUp
        )
        return try JSONEncoder().encode(context).base64EncodedString()
    }
}

private struct RecoveryReminderDeliveryContext: Codable {
    let actions: [RecoveryReminderAction]
    let quietHours: RecoveryQuietHours?
    let followUp: Bool
}
