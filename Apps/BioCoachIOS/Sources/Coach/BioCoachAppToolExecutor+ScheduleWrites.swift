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
        var block = PlannedActivityBlock(
            activityKind: kind,
            startDate: start,
            endDate: start.addingTimeInterval(Double(duration) * 60),
            createdAt: Date()
        )
        block = await attachCalendarEventIfAuthorized(block)
        do {
            try await planRepository.insert(block)
            onDataChanged()
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "id": .string(block.id.uuidString)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "schedule_session",
                    title: "Scheduled \(kind.rawValue)",
                    detail: start.formatted(.dateTime.weekday(.abbreviated).hour().minute()),
                    isMutation: true,
                    undoPayload: "delete_plan:\(block.id.uuidString)"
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
        let moved = PlannedActivityBlock(
            id: existing.id,
            activityKind: existing.activityKind,
            startDate: newStart,
            endDate: newStart.addingTimeInterval(Double(duration) * 60),
            calendarEventId: existing.calendarEventId,
            targetCalendarId: existing.targetCalendarId,
            createdAt: existing.createdAt
        )
        do {
            try await planRepository.delete(id: existing.id)
            try await planRepository.insert(moved)
            await syncUpdatedCalendarEvent(moved)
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
        let existing = await loadPlansSafe().first { $0.id == id }
        do {
            try await planRepository.delete(id: id)
            await deleteCalendarEventIfLinked(existing)
            onDataChanged()
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "delete_planned_session",
                    title: "Removed scheduled block",
                    detail: "Schedule updated",
                    isMutation: true,
                    undoPayload: existing.flatMap { encodeUndoPayload(prefix: "restore_plan", value: $0) }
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

    private func attachCalendarEventIfAuthorized(_ block: PlannedActivityBlock) async
        -> PlannedActivityBlock
    {
        guard await calendarSource.permissionStatus() == .authorized else { return block }
        do {
            let calendars = try await calendarSource.fetchCalendars()
            guard let target = calendars.first(where: \.allowsContentModifications) else { return block }
            let eventId = try await calendarSource.saveOwnedEvent(for: block, inCalendarId: target.id)
            return PlannedActivityBlock(
                id: block.id,
                activityKind: block.activityKind,
                startDate: block.startDate,
                endDate: block.endDate,
                calendarEventId: eventId,
                targetCalendarId: target.id,
                createdAt: block.createdAt
            )
        } catch {
            return block
        }
    }

    private func syncUpdatedCalendarEvent(_ block: PlannedActivityBlock) async {
        guard block.calendarEventId != nil else { return }
        do { try await calendarSource.updateOwnedEvent(for: block) } catch {}
    }

    private func deleteCalendarEventIfLinked(_ block: PlannedActivityBlock?) async {
        guard let block, let eventId = block.calendarEventId else { return }
        do { try await calendarSource.deleteOwnedEvent(eventId: eventId, planId: block.id) } catch {}
    }
}
