import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import Foundation

extension BioCoachAppToolExecutor {
    func executeScheduleWriteTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "schedule_session": await toolScheduleSession(call.arguments)
        case "reschedule_session": await toolRescheduleSession(call.arguments)
        case "delete_planned_session": await toolDeletePlannedSession(call.arguments)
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
            createdAt: Date()
        )
        do {
            try await planRepository.insert(block)
            let saved = await linkCalendarEventSafely(for: block)
            onDataChanged()
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "id": .string(saved.id.uuidString)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "schedule_session",
                    title: "Scheduled \(kind.rawValue)",
                    detail: start.formatted(.dateTime.weekday(.abbreviated).hour().minute()),
                    isMutation: true,
                    undoPayload: "delete_plan:\(saved.id.uuidString)"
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
        guard let existing = await loadPlansSafe().first(where: { $0.id == id }) else {
            return errorOutcome(tool: "reschedule_session", message: "Planned block not found")
        }
        let duration = max(5, min(args["duration_minutes"]?.intValue ?? existing.durationMinutes, 240))
        let moved = makeMovedBlock(from: existing, start: newStart, durationMinutes: duration)
        do {
            try await planRepository.insert(moved)
            try await syncUpdatedCalendarOrRollback(moved: moved, previous: existing)
            onDataChanged()
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "id": .string(moved.id.uuidString)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "reschedule_session",
                    title: "Rescheduled \(moved.activityKind.rawValue)",
                    detail: newStart.formatted(.dateTime.weekday(.abbreviated).hour().minute()),
                    isMutation: true,
                    undoPayload: encodeUndoPayload(prefix: "restore_plan", value: existing)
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
        guard let existing = await loadPlansSafe().first(where: { $0.id == id }) else {
            return errorOutcome(tool: "delete_planned_session", message: "Planned block not found")
        }
        do {
            try await planRepository.delete(id: id)
            try await deleteCalendarEventOrRollback(for: existing)
            onDataChanged()
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "delete_planned_session",
                    title: "Removed scheduled block",
                    detail: "Schedule updated",
                    isMutation: true,
                    undoPayload: encodeUndoPayload(prefix: "restore_deleted_plan", value: existing)
                )
            )
        } catch {
            return errorOutcome(tool: "delete_planned_session", message: "Could not update schedule")
        }
    }

    private func buildStartDate(args: [String: BYOKJSONValue]) -> Date? {
        guard let day = parseDay(args["date"]?.stringValue), let hour = args["hour"]?.intValue else {
            return nil
        }
        let minute = args["minute"]?.intValue ?? 0
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: day)
        comps.hour = max(0, min(hour, 23))
        comps.minute = max(0, min(minute, 59))
        return Calendar.current.date(from: comps)
    }
}
