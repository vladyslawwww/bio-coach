import Foundation
import SpindleDomain
import UserNotifications

/// One way to build notifications, so each opens the right screen and can be put off for an hour.
enum SpindleNotification {
    static let linkKey = "link"
    static let stepKey = "step"
    static let patternKey = "pattern"
    static let finishAction = "spindle.finish"
    static let laterAction = "spindle.later"
    static let plainCategory = "spindle.reminder"

    static func content(
        title: String, body: String, link: SpindleLink, about step: TodayGlance.Step? = nil
    ) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = [linkKey: link.rawValue]
        content.categoryIdentifier = plainCategory
        if let step {
            content.userInfo[stepKey] = step.id
            if step.finishesWithTap {
                content.categoryIdentifier = category(for: step)
            }
        }
        return content
    }

    /// Button titles belong to a category, so each step that can be finished needs its own.
    static func registerCategories(finishing steps: [TodayGlance.Step] = []) async {
        let later = UNNotificationAction(identifier: laterAction, title: "In 1 hour")
        let finishing = steps.filter(\.finishesWithTap).map { step in
            let title = step.kind == .hydrationTarget ? "Log one bottle" : "\(step.title) done"
            return UNNotificationCategory(
                identifier: category(for: step),
                actions: [
                    // Saved data is encrypted while the iPhone is locked.
                    UNNotificationAction(
                        identifier: finishAction, title: title, options: .authenticationRequired
                    ),
                    later,
                ],
                intentIdentifiers: []
            )
        }
        let plain = UNNotificationCategory(
            identifier: plainCategory, actions: [later], intentIdentifiers: []
        )
        let new = Set(finishing + [plain])
        let ids = new.map(\.identifier)
        let center = UNUserNotificationCenter.current()
        // Delivered notifications keep their buttons only while their category exists.
        let old = await center.notificationCategories().filter { !ids.contains($0.identifier) }
        center.setNotificationCategories(old.union(new))
    }

    static func laterID(_ id: String) -> String {
        id.hasSuffix(".later") ? id : id + ".later"
    }

    /// Asks again in an hour. After midnight it can only open the list, because its day is over.
    static func putOff(
        _ reminder: Reminder, at now: Date = .now, calendar: Calendar = .current
    ) async throws {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.userInfo = reminder.info
        content.categoryIdentifier = calendar.isDate(now + 3600, inSameDayAs: now)
            ? reminder.category : plainCategory
        try await UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: laterID(reminder.id),
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false)
        ))
    }

    static var isAllowed: Bool {
        get async {
            let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            return [.authorized, .provisional, .ephemeral].contains(status)
        }
    }

    private static func category(for step: TodayGlance.Step) -> String {
        "\(plainCategory).\(step.id)"
    }
}

extension SpindleNotification {
    /// What a delivered notification says, copied out because Apple's own types cannot cross actors.
    struct Reminder: Sendable {
        let id: String
        let title: String
        let body: String
        let category: String
        /// Everything `content(title:body:link:about:)` attached, so putting it off loses nothing.
        let info: [String: String]
        let shownAt: Date

        var link: SpindleLink {
            info[linkKey].flatMap(SpindleLink.init(rawValue:)) ?? .today
        }

        var step: String? {
            info[stepKey]
        }

        init(_ notification: UNNotification) {
            let content = notification.request.content
            id = notification.request.identifier
            title = content.title
            body = content.body
            category = content.categoryIdentifier
            info = content.userInfo as? [String: String] ?? [:]
            shownAt = notification.date
        }
    }
}
