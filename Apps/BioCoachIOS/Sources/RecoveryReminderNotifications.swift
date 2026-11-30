import BioCoachCoach
import BioCoachDomain
import Foundation
import UserNotifications

private let recoveryReminderDayKey = "recoveryDayID"
private let recoveryReminderSnoozePrefix = "biocoach.recovery.snooze."
private let recoveryReminderAcknowledgedPrefix = "biocoach.recovery.acknowledged."
private let recoveryReminderFollowUpHandledPrefix = "biocoach.recovery.followUpHandled."
private let recoveryReminderFollowUpKey = "recoveryFollowUp"

extension Notification.Name {
    static let bioCoachRecoveryReminderOpened = Self("bioCoachRecoveryReminderOpened")
    static let bioCoachRecoveryReminderSnoozed = Self("bioCoachRecoveryReminderSnoozed")
    static let bioCoachRecoveryReminderSettingsChanged = Self("bioCoachRecoveryReminderSettingsChanged")
}

private enum RecoveryReminderNotificationError: Error {
    case permissionUnavailable
}

@MainActor
final class RecoveryReminderNotificationController: NSObject, RecoveryReminderScheduling,
    UNUserNotificationCenterDelegate
{
    static let shared = RecoveryReminderNotificationController()
    static let requestIdentifier = RecoveryReminderCoordinator.primaryIdentifier
    static let followUpIdentifier = RecoveryReminderCoordinator.followUpIdentifier
    static let discreetPreviewPreferenceKey = "biocoach.recovery.discreetPreview"
    static let enabledPreferenceKey = "biocoach.recovery.enabled"
    static let quietStartPreferenceKey = "biocoach.recovery.quietStart"
    static let quietEndPreferenceKey = "biocoach.recovery.quietEnd"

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

    func schedule(_ delivery: RecoveryReminderDelivery) async throws {
        let settings = await center.notificationSettings()
        guard
            settings.authorizationStatus == .authorized ||
            settings.authorizationStatus == .provisional ||
            settings.authorizationStatus == .ephemeral
        else {
            await cancel(identifier: delivery.identifier)
            throw RecoveryReminderNotificationError.permissionUnavailable
        }
        let content = UNMutableNotificationContent()
        content.title = delivery.preview.title
        content.body = delivery.preview.body
        content.categoryIdentifier = Self.categoryIdentifier
        content.threadIdentifier = Self.requestIdentifier
        content.userInfo = [
            recoveryReminderDayKey: delivery.dayID,
            recoveryReminderFollowUpKey: delivery.schedule.isFollowUp,
        ]
        let fireDate = max(delivery.schedule.fireDate, Date().addingTimeInterval(1))
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: fireDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(
            identifier: delivery.identifier,
            content: content,
            trigger: trigger
        )
        try await center.add(request)
    }

    func scheduleWeeklyReviewAmendment(
        reviewID: String,
        previousRecommendation: String,
        updatedRecommendation: String
    ) async -> Bool {
        let settings = await center.notificationSettings()
        let authorized = settings.authorizationStatus == .authorized ||
            settings.authorizationStatus == .provisional ||
            settings.authorizationStatus == .ephemeral
        let key = "biocoach.weeklyReview.alerted.\(reviewID)"
        let alertedIDs = UserDefaults.standard.bool(forKey: key) ? Set([reviewID]) : []
        let correction = WeeklyReviewCorrection.evaluate(
            reviewID: reviewID,
            previousRecommendation: previousRecommendation,
            updatedRecommendation: updatedRecommendation,
            context: WeeklyReviewCorrection.Context(
                hasLateFitatuEvidence: true,
                notificationsAuthorized: authorized,
                previouslyAlertedReviewIDs: alertedIDs
            )
        )
        guard correction.shouldAlert else { return false }

        let content = UNMutableNotificationContent()
        content.title = "Your weekly review changed"
        let discreet = UserDefaults.standard.bool(forKey: Self.discreetPreviewPreferenceKey)
        content.body = discreet
            ? "Late Fitatu evidence updated your weekly review."
            : "Late Fitatu data changed your next action: \(updatedRecommendation)"
        content.threadIdentifier = "biocoach.weeklyReview"
        do {
            try await center.add(UNNotificationRequest(
                identifier: "biocoach.weeklyReview.\(reviewID)",
                content: content,
                trigger: nil
            ))
            UserDefaults.standard.set(true, forKey: key)
            return true
        } catch {
            return false
        }
    }

    func cancel(identifier: String) async {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    func hasDelivered(identifier: String, dayID: String) async -> Bool {
        let notifications = await center.deliveredNotifications()
        return notifications.contains { notification in
            notification.request.identifier == identifier &&
                notification.request.content.userInfo[recoveryReminderDayKey] as? String == dayID
        }
    }

    func snoozedUntil(dayID: String) -> Date? {
        let timestamp = UserDefaults.standard.double(forKey: Self.snoozeKey(dayID: dayID))
        guard timestamp > 0 else { return nil }
        return Date(timeIntervalSince1970: timestamp)
    }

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

    private func handleResponse(identifier: String, dayID: String) async {
        if identifier == Self.snoozeActionIdentifier {
            await handleSnooze(dayID: dayID)
        } else {
            await handleOpen(dayID: dayID)
        }
    }

    private func handleSnooze(dayID: String) async {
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

    private func handleOpen(dayID: String) async {
        UserDefaults.standard.set(true, forKey: recoveryReminderAcknowledgedPrefix + dayID)
        do {
            try await RecoveryReminderRuntime.coordinator.acknowledge(dayID: dayID)
        } catch {
            postReminderResponse(.bioCoachRecoveryReminderOpened, dayID: dayID)
            return
        }
        postReminderResponse(.bioCoachRecoveryReminderOpened, dayID: dayID)
    }

    private func postReminderResponse(_ name: Notification.Name, dayID: String) {
        NotificationCenter.default.post(
            name: name,
            object: nil,
            userInfo: [recoveryReminderDayKey: dayID]
        )
    }

    private static func snoozeKey(dayID: String) -> String {
        "\(recoveryReminderSnoozePrefix)\(dayID)"
    }
}

actor UserDefaultsRecoveryReminderStateStore: RecoveryReminderStateStoring {
    private let defaults: UserDefaults
    private let prefix = "biocoach.recovery.lifecycle."

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load(dayID: String) async throws -> RecoveryReminderLifecycleState? {
        let saved: RecoveryReminderLifecycleState = if let data = defaults.data(forKey: key(dayID: dayID)) {
            try JSONDecoder().decode(RecoveryReminderLifecycleState.self, from: data)
        } else {
            RecoveryReminderLifecycleState(
                followUpFireDate: nil,
                followUpSent: false,
                acknowledged: false
            )
        }
        return RecoveryReminderLifecycleState(
            followUpFireDate: saved.followUpFireDate,
            followUpSent: saved.followUpSent || defaults.bool(
                forKey: recoveryReminderFollowUpHandledPrefix + dayID
            ),
            acknowledged: saved.acknowledged || defaults.bool(
                forKey: recoveryReminderAcknowledgedPrefix + dayID
            )
        )
    }

    func save(_ state: RecoveryReminderLifecycleState, dayID: String) async throws {
        try defaults.set(JSONEncoder().encode(state), forKey: key(dayID: dayID))
    }

    func clear(dayID: String) async throws {
        defaults.removeObject(forKey: key(dayID: dayID))
    }

    func loadSkippedActionIDs(dayID: String) async -> Set<String> {
        Set(defaults.stringArray(forKey: skippedKey(dayID: dayID)) ?? [])
    }

    func saveSkippedActionIDs(_ actionIDs: Set<String>, dayID: String) async {
        defaults.set(actionIDs.sorted(), forKey: skippedKey(dayID: dayID))
    }

    private func key(dayID: String) -> String {
        "\(prefix)\(dayID)"
    }

    private func skippedKey(dayID: String) -> String {
        "biocoach.recovery.skipped.\(dayID)"
    }
}

@MainActor
enum RecoveryReminderRuntime {
    static let coordinator = RecoveryReminderCoordinator(
        scheduler: RecoveryReminderNotificationController.shared,
        stateStore: UserDefaultsRecoveryReminderStateStore()
    )
}
