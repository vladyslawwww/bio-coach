import Foundation
import SpindleCoach
import SpindleDomain

extension SpindleAppToolExecutor {
    func listCoachCheckIns(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let habits = await CoachHabitReminder.pending().map { item in
            BYOKJSONValue.object([
                "id": .string(item.id.uuidString), "title": .string(item.title),
                "hour": .number(Double(item.hour)), "minute": .number(Double(item.minute)),
                "weekday": item.weekday.map { .number(Double($0)) } ?? .null,
            ])
        }
        return BYOKToolExecutionOutcome(
            output: .object([
                "recurring": .array(habits),
                "timezone": .string(health.calendar.timeZone.identifier),
                "id": CoachFollowUp.scheduledID.map { .string($0.uuidString) } ?? .null,
                "at": CoachFollowUp.due.map { .string(ISO8601DateFormatter().string(from: $0)) } ?? .null,
                "about": CoachFollowUp.topic.map(BYOKJSONValue.string) ?? .null,
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name,
                title: "Read Coach reminders",
                detail: ""
            )
        )
    }

    func cancelCoachCheckIn(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard
            let raw = call.arguments["id"]?.stringValue, let id = UUID(uuidString: raw)
        else { return errorOutcome(tool: call.name, message: "Provide a reminder ID.") }
        if let result = await cancelHabitReminder(id, call: call) {
            return result
        }
        guard let date = CoachFollowUp.due, let topic = CoachFollowUp.topic, CoachFollowUp.cancel(id)
        else { return errorOutcome(tool: call.name, message: "No matching Coach reminder.") }
        return settingChange(call, title: "Cancelled Coach reminder", undo: encodeUndoPayload(
            prefix: "restore_coach_reminder", value: CoachFollowUp.Plan(date: date, topic: topic)
        ))
    }
}
