import Foundation
import SpindleDomain
import UserNotifications

/// One way to build notifications, so each opens the right screen and can be put off for an hour.
enum SpindleNotification {
    static let linkKey = "link"
    static let stepKey = "step"
    static let finishAction = "spindle.finish"
    static let laterAction = "spindle.later"
    static let plainCategory = "spindle.reminder"

    static func content(
        title: String, body: String, link: SpindleLink, finishing step: TodayGlance.Step? = nil
    ) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = [linkKey: link.rawValue]
        content.categoryIdentifier = plainCategory
        if let step, step.finishesWithTap {
            content.userInfo[stepKey] = step.id
            content.categoryIdentifier = category(for: step)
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
                actions: [UNNotificationAction(identifier: finishAction, title: title), later],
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

    /// Asks again in an hour.
    static func putOff(_ request: UNNotificationRequest) async throws {
        try await UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: laterID(request.identifier),
            content: request.content,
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
