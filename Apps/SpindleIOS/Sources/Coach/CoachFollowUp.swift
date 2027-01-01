import Foundation
import SpindleCoach
import SpindleDomain
import UserNotifications

@MainActor
enum CoachFollowUp {
    private static let reminderPreference = "spindle.coach.followup"
    static var due: Date? {
        UserDefaults.standard.object(forKey: reminderPreference) as? Date
    }

    static var topic: String? {
        UserDefaults.standard.string(forKey: reminderPreference + ".about")
    }

    struct Plan: Codable {
        let date: Date
        let topic: String
    }

    static func schedule(_ date: Date, about topic: String) async throws -> UUID {
        guard
            await SpindleNotification.isAllowed, due == nil,
            date.timeIntervalSinceNow >= 60 else { throw FollowUpError.unavailable }
        let id = UUID()
        let content = SpindleNotification.content(title: "Coach check-in", body: topic, link: .coach)
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: date.timeIntervalSinceNow,
            repeats: false
        )
        try await UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: id.uuidString,
            content: content,
            trigger: trigger
        ))
        UserDefaults.standard.set(date, forKey: reminderPreference)
        UserDefaults.standard.set(id.uuidString, forKey: reminderPreference + ".id")
        UserDefaults.standard.set(topic, forKey: reminderPreference + ".about")
        return id
    }

    static func enableNotifications() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    static var scheduledID: UUID? {
        UserDefaults.standard.string(forKey: reminderPreference + ".id").flatMap(UUID.init(uuidString:))
    }

    static func cancel(_ id: UUID) -> Bool {
        guard UserDefaults.standard.string(forKey: reminderPreference + ".id") == id.uuidString
        else { return false }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
            id.uuidString, SpindleNotification.laterID(id.uuidString),
        ])
        UserDefaults.standard.removeObject(forKey: reminderPreference)
        UserDefaults.standard.removeObject(forKey: reminderPreference + ".id")
        UserDefaults.standard.removeObject(forKey: reminderPreference + ".about")
        return true
    }

    static func consume() {
        if
            let raw = UserDefaults.standard.string(forKey: reminderPreference + ".id"),
            let id = UUID(uuidString: raw)
        {
            _ = cancel(id)
        }
    }

    private enum FollowUpError: Error { case unavailable }
}

extension SpindleAppToolExecutor {
    func scheduleCheckIn(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard
            let raw = call.arguments["at"]?.stringValue, let date = ISO8601DateFormatter().date(from: raw),
            let topic = gymText(call.arguments["about"]),
            (60 ... 2_592_000).contains(date.timeIntervalSinceNow), CoachFollowUp.due == nil
        else {
            return errorOutcome(
                tool: call.name,
                message: "Invalid or already scheduled. Do not retry."
            )
        }
        do {
            let id = try await CoachFollowUp.schedule(date, about: topic)
            return BYOKToolExecutionOutcome(
                output: .object(["scheduled": .string(raw)]),
                actionRecord: CoachToolActionRecord(
                    toolName: call.name,
                    title: "Check-in scheduled",
                    detail: date.formatted(),
                    isMutation: true,
                    undoPayload: "cancel_check_in:\(id.uuidString)"
                )
            )
        } catch {
            return errorOutcome(
                tool: call.name,
                message: "Could not schedule. Check notification permission."
            )
        }
    }
}
