import BioCoachCoach
import BioCoachDomain
import Foundation
import UserNotifications

struct CoachHabitReminder: Codable, Equatable, Identifiable {
    static let prefix = "biocoach.habit."
    let id: UUID
    let title: String
    let hour: Int
    let minute: Int
    let weekday: Int?

    static func pending() async -> [Self] {
        await UNUserNotificationCenter.current().pendingNotificationRequests().compactMap { request in
            guard
                request.identifier.hasPrefix(prefix),
                let id = UUID(uuidString: String(request.identifier.dropFirst(prefix.count))),
                let trigger = request.trigger as? UNCalendarNotificationTrigger,
                let hour = trigger.dateComponents.hour, let minute = trigger.dateComponents.minute
            else { return nil }
            return Self(
                id: id,
                title: request.content.body,
                hour: hour,
                minute: minute,
                weekday: trigger.dateComponents.weekday
            )
        }.sorted { ($0.hour, $0.minute, $0.title) < ($1.hour, $1.minute, $1.title) }
    }

    func save() async throws {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        guard [.authorized, .provisional, .ephemeral].contains(status) else { throw ReminderError.permission }
        let content = UNMutableNotificationContent()
        content.title = "Bio-Coach"
        content.body = title
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: DateComponents(hour: hour, minute: minute, weekday: weekday),
            repeats: true
        )
        try await center.add(UNNotificationRequest(
            identifier: Self.prefix + id.uuidString,
            content: content,
            trigger: trigger
        ))
    }

    func cancel() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [Self.prefix + id.uuidString])
    }

    private enum ReminderError: Error { case permission }
}

extension BioCoachToolCatalog {
    static let habitReminderTool = tool(
        "save_habit_reminder",
        "Schedule or edit a daily or weekly reminder. Notifications must be enabled in Coach Settings.",
        props: [
            "id": prop("string", "Existing reminder ID from list_check_ins"),
            "title": prop("string", "Reminder text"),
            "hour": prop("integer", "Local hour, 0 to 23"),
            "minute": prop("integer", "Local minute, 0 to 59"),
            "weekday": prop("integer", "1 for Sunday through 7 for Saturday. Omit for every day."),
        ],
        required: ["title", "hour", "minute"]
    )
}

extension BioCoachAppToolExecutor {
    private struct HabitUndo: Codable {
        let previous: CoachHabitReminder?
        let expected: CoachHabitReminder?
    }

    func saveCoachHabitReminder(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let args = call.arguments
        let id = args["id"]?.stringValue.flatMap(UUID.init(uuidString:))
        let weekday = args["weekday"]?.intValue
        guard
            let title = gymText(args["title"]), let hour = args["hour"]?.intValue,
            let minute = args["minute"]?.intValue,
            (0 ... 23).contains(hour), (0 ... 59).contains(minute),
            args["weekday"] == nil || weekday.map({ (1 ... 7).contains($0) }) == true,
            args["id"] == nil || id != nil
        else { return errorOutcome(
            tool: call.name,
            message: "Provide text, a local hour and minute, and an optional weekday."
        ) }
        let previous = await CoachHabitReminder.pending().first { $0.id == id }
        guard id == nil || previous != nil else { return errorOutcome(
            tool: call.name,
            message: "Reminder was not found."
        ) }
        let record = CoachHabitReminder(
            id: id ?? UUID(),
            title: title,
            hour: hour,
            minute: minute,
            weekday: weekday
        )
        do {
            try await record.save()
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "id": .string(record.id.uuidString)]),
                actionRecord: CoachToolActionRecord(
                    toolName: call.name,
                    title: "Saved recurring reminder",
                    detail: title,
                    isMutation: true,
                    undoPayload: encodeUndoPayload(prefix: "restore_habit_reminder", value: HabitUndo(
                        previous: previous, expected: record
                    ))
                )
            )
        } catch { return errorOutcome(
            tool: call.name,
            message: "Could not save. Enable notifications in Coach Settings."
        ) }
    }

    func cancelHabitReminder(_ id: UUID, call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        guard let reminder = await CoachHabitReminder.pending().first(where: { $0.id == id })
        else { return nil }
        reminder.cancel()
        return settingChange(call, title: "Cancelled recurring reminder", undo: encodeUndoPayload(
            prefix: "restore_habit_reminder", value: HabitUndo(previous: reminder, expected: nil)
        ))
    }

    func undoHabitReminder(_ payload: String) async -> Bool {
        guard
            let undo: HabitUndo = decodeUndoPayload(base64: payload),
            let id = undo.expected?.id ?? undo.previous?.id,
            await CoachHabitReminder.pending().first(where: { $0.id == id }) == undo.expected
        else { return false }
        do {
            if let previous = undo.previous {
                try await previous.save()
            } else {
                undo.expected?.cancel()
            }
            return true
        } catch { return false }
    }
}
