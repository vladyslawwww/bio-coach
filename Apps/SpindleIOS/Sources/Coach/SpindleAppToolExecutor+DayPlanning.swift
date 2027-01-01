import Foundation
import SpindleCoach
import SpindleDomain

extension SpindleToolCatalog {
    static let dayPlanningTools = [
        tool(
            "schedule_movement_breaks",
            "Book a 15-minute walk and a 5-minute standing break in free time between two hours of one day.",
            props: [
                "date": prop("string", "YYYY-MM-DD"),
                "start_hour": prop("integer", "First hour to use, 0-23"),
                "end_hour": prop("integer", "Hour to finish by, 1-24"),
            ],
            required: ["date", "start_hour", "end_hour"]
        ),
        tool(
            "protect_wind_down",
            "Keep an evening free before bed. Moves walks, breaks and conditioning earlier that day. "
                + "Gym sessions stay, so offer to reschedule any it lists.",
            props: [
                "date": prop("string", "YYYY-MM-DD"),
                "hour": prop("integer", "Wind-down start hour 0-23"),
                "minute": prop("integer", "Start minute 0-59 (default 0)"),
                "duration_minutes": prop("integer", "Length in minutes (default 60)"),
            ],
            required: ["date", "hour"]
        ),
        tool(
            "set_routine_pause",
            "Pause the routine for whole days off, such as a holiday or illness. Paused days keep streaks "
                + "and send no reminders. Ask before pausing for a trip found in the calendar.",
            props: [
                "first_day": prop("string", "YYYY-MM-DD"),
                "last_day": prop("string", "YYYY-MM-DD, included in the pause"),
                "resume_now": prop("boolean", "True to end the current pause and cancel later ones"),
            ]
        ),
    ]
}

extension SpindleAppToolExecutor {
    func scheduleMovementBreaks(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let args = call.arguments
        guard
            let day = parseDay(args["date"]?.stringValue).map(health.calendar.startOfDay),
            let first = args["start_hour"]?.intValue, let last = args["end_hour"]?.intValue,
            (0 ... 23).contains(first), (1 ... 24).contains(last), first < last,
            let opens = health.calendar.date(byAdding: .hour, value: first, to: day),
            let closes = health.calendar.date(byAdding: .hour, value: last, to: day),
            closes > health.now()
        else { return errorOutcome(tool: call.name, message: "Choose hours later today or on another day.") }
        let hours = DateInterval(start: max(opens, health.now()), end: closes)
        do {
            let breaks = try await serializedPlanWrite {
                try await linkedPlans.addMovementBreaks(in: hours, now: health.now())
            }
            return planChange(
                call,
                title: "Booked movement breaks",
                plans: breaks,
                undo: encodeUndoPayload(prefix: "delete_plans", value: breaks.map(\.id))
            )
        } catch LinkedPlans.PlanError.noRoom {
            return errorOutcome(
                tool: call.name,
                message: "No free time fits a walk and a break in those hours."
            )
        } catch {
            return errorOutcome(tool: call.name, message: "Could not save the movement breaks.")
        }
    }

    func protectWindDown(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let minutes = max(15, min(call.arguments["duration_minutes"]?.intValue ?? 60, 240))
        guard let start = buildStartDate(args: call.arguments), start > health.now() else {
            return errorOutcome(tool: call.name, message: "Choose a wind-down that has not started yet.")
        }
        let windDown = DateInterval(start: start, duration: Double(minutes) * 60)
        do {
            let (previous, saved) = try await serializedPlanWrite {
                let previous = try await linkedPlans.protectWindDown(windDown, now: health.now())
                return try await (previous, planRepository.fetchAll())
            }
            let movedIDs = Set(previous.map(\.id))
            let gym = saved.filter {
                $0.activityKind == .gym && $0.startDate < windDown.end && $0.endDate > windDown.start
            }
            return planChange(
                call,
                title: previous.isEmpty ? "Wind-down is clear" : "Cleared the wind-down",
                plans: saved.filter { movedIDs.contains($0.id) },
                undo: previous.isEmpty ? nil : encodeUndoPayload(prefix: "restore_plans", value: previous),
                extra: ["gym_sessions_in_wind_down": .array(gym.map(encodePlan))]
            )
        } catch LinkedPlans.PlanError.noRoom {
            return errorOutcome(
                tool: call.name,
                message: "Nothing was moved: that day has no free time before the wind-down."
            )
        } catch {
            return errorOutcome(tool: call.name, message: "Could not move the plans. They stay as they were.")
        }
    }

    private func planChange(
        _ call: BYOKToolCall,
        title: String,
        plans: [PlannedActivityBlock],
        undo: String?,
        extra: [String: BYOKJSONValue] = [:]
    ) -> BYOKToolExecutionOutcome {
        onDataChanged()
        return BYOKToolExecutionOutcome(
            output: .object(extra.merging([
                "ok": .bool(true), "plans": .array(plans.map(encodePlan)),
            ]) { value, _ in value }),
            actionRecord: CoachToolActionRecord(
                toolName: call.name,
                title: title,
                detail: plans.map {
                    "\($0.activityKind.rawValue) \($0.startDate.formatted(date: .omitted, time: .shortened))"
                }.joined(separator: ", "),
                isMutation: undo != nil,
                undoPayload: undo
            )
        )
    }

    func encodePlan(_ plan: PlannedActivityBlock) -> BYOKJSONValue {
        .object([
            "id": .string(plan.id.uuidString),
            "kind": .string(plan.activityKind.rawValue),
            "title": plan.customTitle.map(BYOKJSONValue.string) ?? .null,
            "start": .string(ISO8601DateFormatter().string(from: plan.startDate)),
            "duration_minutes": .number(Double(plan.durationMinutes)),
        ])
    }
}

extension SpindleAppToolExecutor {
    func setRoutinePause(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let previous = wellness.snapshot.routinePauses ?? []
        var next = previous.resuming(on: health.now(), calendar: health.calendar)
        var title = "Resumed your routine"
        var detail = ""
        if call.arguments["resume_now"]?.boolValue != true {
            guard
                let first = parseDay(call.arguments["first_day"]?.stringValue),
                let last = parseDay(call.arguments["last_day"]?.stringValue)
            else {
                return errorOutcome(tool: call.name, message: "Give the first and last day as YYYY-MM-DD.")
            }
            do {
                try next.append(RoutinePause(firstDay: first, lastDay: last))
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
            output: .object(["ok": .bool(true)]),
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

    func undoRoutinePause(base64: String) async -> Bool {
        guard
            let undo: GuardedUndo<[RoutinePause]> = decodeUndoPayload(base64: base64),
            undo.applies(to: wellness.snapshot.routinePauses ?? [])
        else { return false }
        return await wellness.saveRoutinePauses(undo.previous ?? [])
    }
}
