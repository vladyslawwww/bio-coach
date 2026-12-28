import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func executeScheduleWriteTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "schedule_session": await toolScheduleSession(call.arguments)
        case "delete_planned_session": await toolDeletePlannedSession(call.arguments)
        default: nil
        }
    }

    func undo(payload: String) async -> Bool {
        let parts = payload.split(separator: ":", maxSplits: 2).map(String.init)
        guard let kind = parts.first else { return false }
        if kind == "delete_set", parts.count == 3 {
            return await undoDeleteSet(sessionText: parts[1], setText: parts[2])
        }
        guard parts.count == 2, let id = UUID(uuidString: parts[1]) else { return false }
        switch kind {
        case "delete_routine":
            await fitNotes.deleteRoutine(id: id)
            return true
        case "delete_plan":
            return await undoDeletePlan(id: id)
        case "delete_memory":
            return await undoDeleteMemory(id: id)
        default:
            return false
        }
    }

    private func undoDeleteSet(sessionText: String, setText: String) async -> Bool {
        guard let sID = UUID(uuidString: sessionText), let setID = UUID(uuidString: setText) else {
            return false
        }
        do {
            try await trainingStore.coordinator.deleteDirectSet(sessionID: sID, setID: setID)
            onDataChanged()
            return true
        } catch { return false }
    }

    private func undoDeletePlan(id: UUID) async -> Bool {
        do {
            try await planRepository.delete(id: id)
            onDataChanged()
            return true
        } catch { return false }
    }

    private func undoDeleteMemory(id: UUID) async -> Bool {
        do {
            try await memoryRepository.delete(id: id)
            return true
        } catch { return false }
    }

    private func toolScheduleSession(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard
            let kindRaw = args["kind"]?.stringValue,
            let kind = PlannedActivityKind(rawValue: kindRaw),
            let day = parseDay(args["date"]?.stringValue),
            let hour = args["hour"]?.intValue
        else { return errorOutcome(tool: "schedule_session", message: "Invalid kind, date, or hour") }
        let minute = args["minute"]?.intValue ?? 0
        let duration = max(5, min(args["duration_minutes"]?.intValue ?? 45, 240))
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: day)
        comps.hour = max(0, min(hour, 23))
        comps.minute = max(0, min(minute, 59))
        guard let start = Calendar.current.date(from: comps) else {
            return errorOutcome(tool: "schedule_session", message: "Could not build start time")
        }
        let block = PlannedActivityBlock(
            activityKind: kind,
            startDate: start,
            endDate: start.addingTimeInterval(Double(duration) * 60),
            createdAt: Date()
        )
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

    private func toolDeletePlannedSession(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard let id = args["id"]?.stringValue.flatMap(UUID.init) else {
            return errorOutcome(tool: "delete_planned_session", message: "Invalid id")
        }
        do {
            try await planRepository.delete(id: id)
            onDataChanged()
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "delete_planned_session",
                    title: "Removed scheduled block",
                    detail: "Schedule updated",
                    isMutation: true
                )
            )
        } catch {
            return errorOutcome(tool: "delete_planned_session", message: "Could not update schedule")
        }
    }
}
