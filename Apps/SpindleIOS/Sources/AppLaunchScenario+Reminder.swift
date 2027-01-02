#if DEBUG
    import SpindleDomain
    import UIKit
    import UserNotifications

    @MainActor
    extension AppLaunchScenario {
        /// Sends one real reminder once the app is left, because iOS shows no banner over an open app. A UI
        /// test then answers it from outside.
        static func sendRequestedReminder() async throws {
            guard
                current() != nil,
                ProcessInfo.processInfo.arguments.contains("--spindle-reminder")
            else { return }
            UserDefaults.standard.removeObject(forKey: SpindleAppDelegate.linkKey)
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
            center.removePendingNotificationRequests(withIdentifiers: ["spindle.ui-test"])
            center.removeDeliveredNotifications(withIdentifiers: ["spindle.ui-test"])
            guard try await center.requestAuthorization(options: [.alert]) else { return }
            await BackgroundWaiter().wait()
            let backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "spindle.ui-test")
            defer {
                if backgroundTask != .invalid {
                    UIApplication.shared.endBackgroundTask(backgroundTask)
                }
            }
            try await center.add(UNNotificationRequest(
                identifier: "spindle.ui-test",
                content: SpindleNotification.content(
                    title: "Sample reminder", body: "Sent by a UI test.", link: .training, about: step
                ),
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)
            ))
        }
    }

    @MainActor
    private final class BackgroundWaiter {
        private var token: (any NSObjectProtocol)?

        func wait() async {
            guard UIApplication.shared.applicationState != .background else { return }
            await withCheckedContinuation { continuation in
                token = NotificationCenter.default.addObserver(
                    forName: UIApplication.didEnterBackgroundNotification,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.clear()
                        continuation.resume()
                    }
                }
            }
        }

        private func clear() {
            if let token {
                NotificationCenter.default.removeObserver(token)
            }
            token = nil
        }
    }
#endif
