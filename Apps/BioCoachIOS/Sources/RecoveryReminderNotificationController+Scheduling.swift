import BioCoachCoach
import BioCoachDomain
import Foundation
import UserNotifications

extension RecoveryReminderNotificationController {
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
        try await withCheckedThrowingContinuation { continuation in
            center.requestAuthorization(options: [.alert, .sound]) { @Sendable granted, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: granted)
                }
            }
        }
    }

    func schedule(_ delivery: RecoveryReminderDelivery) async throws {
        guard await notificationsAuthorized() else {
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
        try await enqueue(request)
    }

    func scheduleWeeklyReviewAmendment(
        reviewID: String,
        previousRecommendation: String,
        updatedRecommendation: String
    ) async -> Bool {
        let key = "biocoach.weeklyReview.alerted.\(reviewID)"
        guard !inFlightWeeklyReviewAlerts.contains(reviewID), !UserDefaults.standard.bool(forKey: key) else {
            return false
        }
        inFlightWeeklyReviewAlerts.insert(reviewID)
        let authorized = await notificationsAuthorized()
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
        guard correction.shouldAlert else {
            inFlightWeeklyReviewAlerts.remove(reviewID)
            return false
        }

        let content = UNMutableNotificationContent()
        content.title = "Your weekly review changed"
        let discreet = UserDefaults.standard.bool(forKey: Self.discreetPreviewPreferenceKey)
        content.body = discreet
            ? "New data updated your weekly review."
            : "Late Fitatu data changed your next action: \(updatedRecommendation)"
        content.threadIdentifier = "biocoach.weeklyReview"
        do {
            try await enqueue(UNNotificationRequest(
                identifier: "biocoach.weeklyReview.\(reviewID)",
                content: content,
                trigger: nil
            ))
            UserDefaults.standard.set(true, forKey: key)
            inFlightWeeklyReviewAlerts.remove(reviewID)
            return true
        } catch {
            inFlightWeeklyReviewAlerts.remove(reviewID)
            return false
        }
    }

    private func enqueue(_ request: UNNotificationRequest) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            center.add(request) { @Sendable error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    func cancel(identifier: String) async {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    func hasDelivered(identifier: String, dayID: String) async -> Bool {
        await withCheckedContinuation { continuation in
            center.getDeliveredNotifications { @Sendable notifications in
                let found = notifications.contains { notification in
                    notification.request.identifier == identifier &&
                        notification.request.content.userInfo[recoveryReminderDayKey] as? String == dayID
                }
                continuation.resume(returning: found)
            }
        }
    }

    private func notificationsAuthorized() async -> Bool {
        await withCheckedContinuation { continuation in
            center.getNotificationSettings { @Sendable settings in
                let status = settings.authorizationStatus
                continuation
                    .resume(returning: status == .authorized || status == .provisional || status ==
                        .ephemeral)
            }
        }
    }

    func snoozedUntil(dayID: String) -> Date? {
        let timestamp = UserDefaults.standard.double(forKey: Self.snoozeKey(dayID: dayID))
        guard timestamp > 0 else { return nil }
        return Date(timeIntervalSince1970: timestamp)
    }
}
