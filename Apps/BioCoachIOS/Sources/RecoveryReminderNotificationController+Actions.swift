import Foundation
import UserNotifications

extension RecoveryReminderNotificationController {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let userInfo = notification.request.content.userInfo
        if
            userInfo[recoveryReminderFollowUpKey] as? Bool == true,
            let dayID = userInfo[recoveryReminderDayKey] as? String
        {
            UserDefaults.standard.set(true, forKey: recoveryReminderFollowUpHandledPrefix + dayID)
        }
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        guard let dayID = userInfo[recoveryReminderDayKey] as? String else {
            completionHandler()
            return
        }
        let identifier = response.actionIdentifier
        Task { @MainActor in
            await Self.shared.handleResponse(identifier: identifier, dayID: dayID)
        }
        completionHandler()
    }

    func handleResponse(identifier: String, dayID: String) async {
        if identifier == Self.snoozeActionIdentifier {
            await handleSnooze(dayID: dayID)
        } else {
            await handleOpen(dayID: dayID)
        }
    }

    func handleSnooze(dayID: String) async {
        let snoozeDate = Date().addingTimeInterval(30 * 60)
        UserDefaults.standard.set(
            snoozeDate.timeIntervalSince1970,
            forKey: Self.snoozeKey(dayID: dayID)
        )
        UserDefaults.standard.set(true, forKey: recoveryReminderFollowUpHandledPrefix + dayID)
        do {
            try await RecoveryReminderRuntime.coordinator.markFollowUpHandled(dayID: dayID)
        } catch {
            postReminderResponse(.bioCoachRecoveryReminderSnoozed, dayID: dayID)
            return
        }
        postReminderResponse(.bioCoachRecoveryReminderSnoozed, dayID: dayID)
    }

    func handleOpen(dayID: String) async {
        UserDefaults.standard.set(true, forKey: recoveryReminderAcknowledgedPrefix + dayID)
        do {
            try await RecoveryReminderRuntime.coordinator.acknowledge(dayID: dayID)
        } catch {
            postReminderResponse(.bioCoachRecoveryReminderOpened, dayID: dayID)
            return
        }
        postReminderResponse(.bioCoachRecoveryReminderOpened, dayID: dayID)
    }

    func postReminderResponse(_ name: Notification.Name, dayID: String) {
        NotificationCenter.default.post(
            name: name,
            object: nil,
            userInfo: [recoveryReminderDayKey: dayID]
        )
    }

    static func snoozeKey(dayID: String) -> String {
        "\(recoveryReminderSnoozePrefix)\(dayID)"
    }
}
