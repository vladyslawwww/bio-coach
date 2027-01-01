import Foundation
import SpindleCoach
import SpindleDomain

extension SpindleToolCatalog {
    static let routinePauseTool = tool(
        "set_routine_pause",
        "Pause the routine for whole days off, such as a holiday or illness. Paused days keep streaks "
            + "and send no reminders. Other pauses stay, and overlapping ones are joined. "
            + "Returns every pause. Ask before pausing for a trip found in the calendar.",
        props: [
            "first_day": prop("string", "YYYY-MM-DD"),
            "last_day": prop("string", "YYYY-MM-DD, included in the pause"),
            "resume_now": prop("boolean", "True to end the current pause and cancel later ones"),
        ]
    )
}

extension SpindleAppToolExecutor {
    func setRoutinePause(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let previous = wellness.snapshot.routinePauses ?? []
        var next = previous
        var title = "Resumed your routine"
        var detail = ""
        if call.arguments["resume_now"]?.boolValue == true {
            next = previous.resuming(on: health.now(), calendar: health.calendar)
        } else {
            guard
                let first = parseDay(call.arguments["first_day"]?.stringValue),
                let last = parseDay(call.arguments["last_day"]?.stringValue)
            else {
                return errorOutcome(tool: call.name, message: "Give the first and last day as YYYY-MM-DD.")
            }
            do {
                next = try previous.adding(
                    RoutinePause(firstDay: first, lastDay: last),
                    calendar: health.calendar
                )
            } catch {
                return errorOutcome(tool: call.name, message: "The last day is before the first day.")
            }
            title = "Paused your routine"
            detail = (first ..< last).formatted(.interval.day().month())
        }
        guard await wellness.saveRoutinePauses(next) else {
            return errorOutcome(tool: call.name, message: "Could not save the pause.")
        }
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true), "pauses": .array(next.map(encodePause))]),
            actionRecord: CoachToolActionRecord(
                toolName: call.name,
                title: title,
                detail: detail,
                isMutation: true,
                undoPayload: encodeUndoPayload(
                    prefix: "restore_routine_pauses",
                    value: GuardedUndo(expected: next, previous: previous)
                )
            )
        )
    }

    private func encodePause(_ pause: RoutinePause) -> BYOKJSONValue {
        func day(_ date: Date) -> BYOKJSONValue {
            .string(DailyHealthSnapshot.dayIdentifier(for: date, calendar: health.calendar))
        }
        return .object(["first_day": day(pause.firstDay), "last_day": day(pause.lastDay)])
    }

    func undoRoutinePause(base64: String) async -> Bool {
        guard
            let undo: GuardedUndo<[RoutinePause]> = decodeUndoPayload(base64: base64),
            undo.applies(to: wellness.snapshot.routinePauses ?? [])
        else { return false }
        return await wellness.saveRoutinePauses(undo.previous ?? [])
    }
}
