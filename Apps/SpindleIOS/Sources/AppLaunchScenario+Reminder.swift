#if DEBUG
    import SpindleDomain
    import SpindlePersistence
    import UIKit
    import UserNotifications

    @MainActor
    extension AppLaunchScenario {
        /// The routine that a reminder button changes in a scenario, apart from the saved one. The next
        /// launch reads the change from it.
        static let reminderRoutine = DailyRoutineRepository(
            file: .temporaryDirectory.appending(path: "spindle.ui-test/routine.json")
        )
        private static let reminderID = "spindle.ui-test"
        private static let outcomeID = "spindle.ui-test.outcome"
        private static let stepID = "ui-test"

        /// Sends one real reminder that comes after the app is left, because iOS shows no banner over an
        /// open app. A UI test then answers it from outside. The next launch reports in the same way what
        /// the answer did.
        static func sendRequestedReminder() async throws {
            let arguments = ProcessInfo.processInfo.arguments
            guard current() != nil else { return }
            if arguments.contains("--spindle-reminder-permission") {
                if try await isAllowed() {
                    showThatReminderIsReady()
                }
            } else if arguments.contains("--spindle-reminder") {
                try await send(reminderID, sampleReminder())
            } else if arguments.contains("--spindle-reminder-outcome") {
                try await send(outcomeID, outcome())
            }
        }

        private static func sampleReminder() async throws -> UNNotificationContent {
            UserDefaults.standard.removeObject(forKey: SpindleAppDelegate.linkKey)
            let item = try RoutineItem(id: stepID, kind: .eveningCloseout, title: "Sample")
            try await reminderRoutine.saveConfig(DailyRoutineConfig(items: [item]))
            try await reminderRoutine.clearOverride(itemID: stepID, dayID: today)
            let step = TodayGlance.Step(
                id: stepID,
                title: item.title,
                detail: "",
                kind: item.kind,
                slot: item.slot,
                finishesWithTap: true
            )
            await SpindleNotification.registerCategories(finishing: [step])
            return SpindleNotification.content(
                title: "Sample reminder", body: "Sent by a UI test.", link: .training, about: step
            )
        }

        /// Read back from iOS and from the saved routine, not from what the button handler remembers.
        private static func outcome() async throws -> UNNotificationContent {
            let later = await UNUserNotificationCenter.current().pendingNotificationRequests()
                .first { $0.identifier == SpindleNotification.laterID(reminderID) }
            let wait = (later?.trigger as? UNTimeIntervalNotificationTrigger).map { Int($0.timeInterval) }
            let isSame = later?.content.userInfo[SpindleNotification.stepKey] as? String == stepID
            let done = try await reminderRoutine.loadArchive().override(for: today).completedItemIDs
            return SpindleNotification.content(
                title: "Outcome: later \(isSame ? wait ?? 0 : 0), done \(done.count)",
                body: "Sent by a UI test.",
                link: .today
            )
        }

        private static var today: String {
            DailyHealthSnapshot.dayIdentifier(for: .now, calendar: .current)
        }

        /// The banner has to come after the app is left. A slow simulator needs half a minute for that.
        private static func send(_ id: String, _ content: UNNotificationContent) async throws {
            let center = UNUserNotificationCenter.current()
            let old = [reminderID, SpindleNotification.laterID(reminderID), outcomeID]
            center.removePendingNotificationRequests(withIdentifiers: old)
            center.removeDeliveredNotifications(withIdentifiers: old)
            guard try await isAllowed() else { return }
            // Sent before the app is left, because iOS may suspend it before it can do anything more.
            try await center.add(UNNotificationRequest(
                identifier: id,
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 45, repeats: false)
            ))
            showThatReminderIsReady()
        }

        private static func isAllowed() async throws -> Bool {
            try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
        }

        /// Tells the test that it can leave the app. A new element, because a test does not see
        /// a name that an element gets later.
        private static func showThatReminderIsReady() {
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                let label = UILabel(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
                label.accessibilityLabel = "Reminder ready"
                label.isAccessibilityElement = true
                scene.windows.first?.addSubview(label)
            }
        }
    }
#endif
