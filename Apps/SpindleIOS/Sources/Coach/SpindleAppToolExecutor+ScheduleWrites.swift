import Foundation
import SpindleCoach
import SpindleDomain
import SpindlePersistence

extension SpindleAppToolExecutor {
    func executeScheduleWriteTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "schedule_session": await toolScheduleSession(call.arguments)
        case "reschedule_session": await toolRescheduleSession(call.arguments)
        case "delete_planned_session": await toolDeletePlannedSession(call.arguments)
        case "schedule_movement_breaks": await scheduleMovementBreaks(call)
        case "protect_wind_down": await protectWindDown(call)
        case "set_routine_pause": await setRoutinePause(call)
        default: nil
        }
    }

    private func toolScheduleSession(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard
            let kindRaw = args["kind"]?.stringValue,
            let kind = PlannedActivityKind(rawValue: kindRaw),
            let start = buildStartDate(args: args)
        else { return errorOutcome(tool: "schedule_session", message: "Invalid kind, date, or hour") }
        let duration = max(5, min(args["duration_minutes"]?.intValue ?? 45, 240))
        let block = PlannedActivityBlock(
            activityKind: kind,
            startDate: start,
            endDate: start.addingTimeInterval(Double(duration) * 60),
            createdAt: health.now(),
            customTitle: gymText(args["title"]),
            location: gymText(args["location"]),
            notes: gymText(args["notes"])
        )
        do {
            let saved = try await serializedPlanWrite {
                try await linkedPlans.add(block)
            }
            onDataChanged()
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "id": .string(saved.id.uuidString)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "schedule_session",
                    title: "Scheduled \(kind.rawValue)",
                    detail: start.formatted(.dateTime.weekday(.abbreviated).hour().minute()),
                    isMutation: true,
                    undoPayload: encodeUndoPayload(prefix: "delete_plans", value: [saved.id])
                )
            )
        } catch {
            return errorOutcome(tool: "schedule_session", message: "Could not save schedule")
        }
    }

    private func toolRescheduleSession(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard
            let id = args["id"]?.stringValue.flatMap(UUID.init),
            let newStart = buildStartDate(args: args)
        else { return errorOutcome(tool: "reschedule_session", message: "Invalid id, date, or hour") }
        do {
            let pair: (existing: PlannedActivityBlock, moved: PlannedActivityBlock)? =
                try await serializedPlanWrite {
                    guard let existing = try await planRepository.fetchAll().first(where: { $0.id == id })
                    else {
                        return nil
                    }
                    let duration = max(
                        5, min(args["duration_minutes"]?.intValue ?? existing.durationMinutes, 240)
                    )
                    let moved = existing.scheduled(
                        from: newStart,
                        to: newStart.addingTimeInterval(Double(duration) * 60)
                    )
                    try await linkedPlans.replace([existing], with: [moved])
                    return (existing, moved)
                }
            guard let pair else {
                return errorOutcome(tool: "reschedule_session", message: "Planned block not found")
            }
            onDataChanged()
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "id": .string(pair.moved.id.uuidString)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "reschedule_session",
                    title: "Rescheduled \(pair.moved.activityKind.rawValue)",
                    detail: newStart.formatted(.dateTime.weekday(.abbreviated).hour().minute()),
                    isMutation: true,
                    undoPayload: encodeUndoPayload(prefix: "restore_plans", value: [pair.existing])
                )
            )
        } catch {
            return errorOutcome(tool: "reschedule_session", message: "Could not reschedule block")
        }
    }

    private func toolDeletePlannedSession(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard let id = args["id"]?.stringValue.flatMap(UUID.init) else {
            return errorOutcome(tool: "delete_planned_session", message: "Invalid id")
        }
        do {
            let deleted = try await serializedPlanWrite { try await linkedPlans.remove(id: id) }
            guard let existing = deleted else {
                return errorOutcome(tool: "delete_planned_session", message: "Planned block not found")
            }
            onDataChanged()
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "delete_planned_session",
                    title: "Removed scheduled block",
                    detail: "Schedule updated",
                    isMutation: true,
                    undoPayload: encodeUndoPayload(prefix: "restore_plans", value: [existing])
                )
            )
        } catch {
            return errorOutcome(tool: "delete_planned_session", message: "Could not update schedule")
        }
    }

    func buildStartDate(args: [String: BYOKJSONValue]) -> Date? {
        guard let day = parseDay(args["date"]?.stringValue), let hour = args["hour"]?.intValue else {
            return nil
        }
        let minute = args["minute"]?.intValue ?? 0
        guard (0 ... 23).contains(hour), (0 ... 59).contains(minute) else { return nil }
        var comps = health.calendar.dateComponents([.year, .month, .day], from: day)
        comps.hour = hour
        comps.minute = minute
        return health.calendar.date(from: comps)
    }
}
