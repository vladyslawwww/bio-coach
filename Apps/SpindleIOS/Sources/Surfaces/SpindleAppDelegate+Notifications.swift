import SpindleDomain
import UserNotifications

extension SpindleAppDelegate: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler done: @escaping @Sendable () -> Void
    ) {
        // Immutable, and iOS hands it over for good. Apple has not marked it safe to send.
        nonisolated(unsafe) let response = response
        Task {
            await answer(response)
            // iOS stops the app when this is called off the main thread, as the async form does.
            await MainActor.run { done() }
        }
    }

    nonisolated func answer(_ response: UNNotificationResponse) async {
        let request = response.notification.request
        let link = (request.content.userInfo[SpindleNotification.linkKey] as? String)
            .flatMap(SpindleLink.init(rawValue:)) ?? .today
        let pattern = request.content.userInfo[SpindleNotification.patternKey] as? String
        do {
            switch response.actionIdentifier {
            case SpindleNotification.laterAction:
                try await SpindleNotification.putOff(request)
            case SpindleNotification.finishAction:
                guard let step = request.content.userInfo[SpindleNotification.stepKey] as? String
                else { return }
                try await finish(step, shownAt: response.notification.date)
            case UNNotificationDefaultActionIdentifier:
                await Self.open(link, patternID: pattern)
            default: return
            }
        } catch {
            // The app then shows the step as still open instead of losing the tap.
            await Self.open(link)
        }
    }

    /// Counts for the day the reminder came, so answering after midnight never ticks off the next day.
    private func finish(_ step: String, shownAt date: Date) async throws {
        let day = DailyHealthSnapshot.dayIdentifier(for: date, calendar: .current)
        try await surfaces.perform(.finishStep(id: step, dayID: day))
    }
}
