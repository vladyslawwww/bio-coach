import BioCoachCoach
import BioCoachDomain
import Foundation
import UserNotifications

@MainActor
enum CoachFollowUp {
    private static let reminderPreference = "biocoach.coach.followup"
    static var due: Date? {
        UserDefaults.standard.object(forKey: reminderPreference) as? Date
    }

    static func schedule(_ date: Date) async throws -> UUID {
        let center = UNUserNotificationCenter.current()
        guard
            try await center.requestAuthorization(options: [.alert, .sound]),
            due == nil, date.timeIntervalSinceNow >= 60 else { throw FollowUpError.unavailable }
        let id = UUID()
        let content = UNMutableNotificationContent()
        content.title = "Bio-Coach"
        content.body = "Ready for your check-in? Open Coach to review your progress."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: date.timeIntervalSinceNow,
            repeats: false
        )
        try await center.add(UNNotificationRequest(
            identifier: id.uuidString,
            content: content,
            trigger: trigger
        ))
        UserDefaults.standard.set(date, forKey: reminderPreference)
        UserDefaults.standard.set(id.uuidString, forKey: reminderPreference + ".id")
        return id
    }

    static func cancel(_ id: UUID) -> Bool {
        guard UserDefaults.standard.string(forKey: reminderPreference + ".id") == id.uuidString
        else { return false }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString])
        UserDefaults.standard.removeObject(forKey: reminderPreference)
        UserDefaults.standard.removeObject(forKey: reminderPreference + ".id")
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

extension CoachHarnessStore {
    func approveTool(_ detail: String) async -> Bool {
        guard chatVisible, pendingApproval == nil else { return false }
        return await withCheckedContinuation { continuation in
            approvalReply = continuation
            pendingApproval = detail
        }
    }

    func resolveApproval(_ accepted: Bool) {
        let reply = approvalReply
        approvalReply = nil
        pendingApproval = nil
        reply?.resume(returning: accepted)
    }
}

extension BioCoachAppToolExecutor {
    func scheduleCheckIn(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard
            let raw = call.arguments["at"]?.stringValue, let date = ISO8601DateFormatter().date(from: raw),
            (60 ... 2_592_000).contains(date.timeIntervalSinceNow), CoachFollowUp.due == nil,
            await approve(
                "Schedule a reminder for \(date.formatted())? " +
                    "Proactive check-in uses your API key for a review when you open Coach after this time."
            )
        else {
            return errorOutcome(
                tool: call.name,
                message: "Invalid, declined or already scheduled. Do not retry."
            )
        }
        do {
            let id = try await CoachFollowUp.schedule(date)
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
