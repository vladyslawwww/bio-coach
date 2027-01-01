import SpindleDomain
import UserNotifications

extension SpindleAppDelegate: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler done: @escaping @Sendable () -> Void
    ) {
        let action = response.actionIdentifier
        let reminder = SpindleNotification.Reminder(response.notification)
        // iOS stops the app when `done` is called off the main thread, as the async form does.
        Task { @MainActor in
            await answer(reminder, with: action)
            done()
        }
    }

    private func answer(_ reminder: SpindleNotification.Reminder, with action: String) async {
        do {
            switch action {
            case SpindleNotification.laterAction:
                try await SpindleNotification.putOff(reminder)
            case SpindleNotification.finishAction:
                guard let step = reminder.step else { return }
                try await finish(step, shownAt: reminder.shownAt)
            case UNNotificationDefaultActionIdentifier:
                Self.open(reminder.link, patternID: reminder.info[SpindleNotification.patternKey])
            default: return
            }
        } catch {
            // The app then shows the step as still open instead of losing the tap.
            Self.open(reminder.link, patternID: reminder.info[SpindleNotification.patternKey])
        }
    }

    /// Counts for the day the reminder came, so answering after midnight never ticks off the next day.
    private func finish(_ step: String, shownAt date: Date) async throws {
        let day = DailyHealthSnapshot.dayIdentifier(for: date, calendar: .current)
        try await surfaces.perform(.finishStep(id: step, dayID: day))
    }
}
