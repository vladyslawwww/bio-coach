import Foundation
import SpindleClew
import SpindleDomain

extension SpindleAppToolExecutor {
    func listClewCheckIns(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let habits = await ClewHabitReminder.pending().map { item in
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
                "id": ClewFollowUp.scheduledID.map { .string($0.uuidString) } ?? .null,
                "at": ClewFollowUp.due.map { .string(ISO8601DateFormatter().string(from: $0)) } ?? .null,
                "about": ClewFollowUp.topic.map(BYOKJSONValue.string) ?? .null,
            ]),
            actionRecord: ClewToolActionRecord(
                toolName: call.name,
                title: "Read Clew reminders",
                detail: ""
            )
        )
    }

    func cancelClewCheckIn(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard
            let raw = call.arguments["id"]?.stringValue, let id = UUID(uuidString: raw)
        else { return errorOutcome(tool: call.name, message: "Provide a reminder ID.") }
        if let result = await cancelHabitReminder(id, call: call) {
            return result
        }
        guard let date = ClewFollowUp.due, let topic = ClewFollowUp.topic, ClewFollowUp.cancel(id)
        else { return errorOutcome(tool: call.name, message: "No matching Clew reminder.") }
        return settingChange(call, title: "Cancelled Clew reminder", undo: encodeUndoPayload(
            prefix: "restore_clew_reminder", value: ClewFollowUp.Plan(date: date, topic: topic)
        ))
    }
}
