#if DEBUG
    import SpindleDomain
    import UIKit
    import UserNotifications

    extension AppLaunchScenario {
        /// Sends one real reminder once the app is left, because iOS shows no banner over an open app. A UI
        /// test then answers it from outside.
        static func sendRequestedReminder() async throws {
            guard
                current() != nil,
                ProcessInfo.processInfo.arguments.contains("--spindle-reminder")
            else { return }
            // No saved list has this step, so finishing it changes nothing.
            let step = TodayGlance.Step(
                id: "ui-test",
                title: "Sample",
                detail: "",
                kind: .eveningCloseout,
                slot: .evening,
                finishesWithTap: true
            )
            await SpindleNotification.registerCategories(finishing: [step])
            let center = UNUserNotificationCenter.current()
            guard try await center.requestAuthorization(options: [.alert]) else { return }
            let left = NotificationCenter.default
                .notifications(named: UIApplication.didEnterBackgroundNotification)
            for await _ in left.map({ _ in true }) {
                break
            }
            try await center.add(UNNotificationRequest(
                identifier: "spindle.ui-test",
                content: SpindleNotification.content(
                    title: "Sample reminder", body: "Sent by a UI test.", link: .training, about: step
                ),
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
            ))
        }
    }
#endif
