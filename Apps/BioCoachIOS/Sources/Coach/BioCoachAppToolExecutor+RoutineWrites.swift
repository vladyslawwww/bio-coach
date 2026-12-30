import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func executeRoutineWriteTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "save_routine": await toolSaveRoutine(call.arguments)
        case "delete_routine": await toolDeleteRoutine(call.arguments)
        case "start_routine_today": toolStartRoutineToday(call.arguments)
        default: nil
        }
    }

    private func toolSaveRoutine(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard
            let name = args["name"]?.stringValue,
            let rawList = args["exercises"]?.arrayValue,
            !rawList.isEmpty
        else { return errorOutcome(tool: "save_routine", message: "Routine requires name and exercises") }
        let existingID = args["id"]?.stringValue.flatMap(UUID.init)
        let previous = fitNotes.routines.first { $0.id == existingID }
        guard args["id"] == nil || previous != nil else {
            return errorOutcome(tool: "save_routine", message: "Unknown routine ID")
        }
        let items = routineItems(rawList, previous: previous)
        guard items.count == rawList.count else {
            return errorOutcome(
                tool: "save_routine",
                message: "Invalid exercise or unverified media. Nothing saved."
            )
        }
        let routine = WorkoutRoutine(
            id: existingID ?? UUID(),
            name: name,
            exercises: items,
            notes: args["notes"]?.stringValue ?? previous?.notes,
            updatedAt: Date()
        )
        await fitNotes.saveRoutine(routine)
        guard fitNotes.routines.contains(where: { $0.id == routine.id && $0.exercises == items }) else {
            return errorOutcome(tool: "save_routine", message: "Could not verify routine save")
        }
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true), "id": .string(routine.id.uuidString)]),
            actionRecord: CoachToolActionRecord(
                toolName: "save_routine",
                title: "Saved routine \(routine.name)",
                detail: "\(items.count) exercises",
                isMutation: true,
                undoPayload: encodeUndoPayload(
                    prefix: "undo_routine",
                    value: RoutineChange(previous: previous, applied: routine)
                )
            )
        )
    }

    private struct RoutineChange: Codable {
        let previous: WorkoutRoutine?
        let applied: WorkoutRoutine
    }

    func undoRoutineChange(_ payload: String) async -> Bool {
        guard
            let change: RoutineChange = decodeUndoPayload(base64: payload),
            fitNotes.routines.contains(change.applied) else { return false }
        guard let previous = change.previous
        else { return await fitNotes.deleteRoutine(id: change.applied.id) }
        await fitNotes.saveRoutine(previous)
        return fitNotes.routines.contains(previous)
    }

    private func toolDeleteRoutine(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let byID = args["id"]?.stringValue.flatMap(UUID.init)
        let byName = args["name"]?.stringValue?.lowercased()
        guard let target = fitNotes.routines.first(where: {
            (byID != nil && $0.id == byID) || (byName != nil && $0.name.lowercased() == byName)
        }) else { return errorOutcome(tool: "delete_routine", message: "Routine not found") }
        let deleted = await fitNotes.deleteRoutine(id: target.id)
        guard deleted else {
            return errorOutcome(tool: "delete_routine", message: "Could not delete routine")
        }
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true)]),
            actionRecord: CoachToolActionRecord(
                toolName: "delete_routine",
                title: "Deleted routine",
                detail: target.name,
                isMutation: true
            )
        )
    }

    private func toolStartRoutineToday(_ args: [String: BYOKJSONValue]) -> BYOKToolExecutionOutcome {
        let query = args["name"]?.stringValue?.lowercased() ?? ""
        guard let baseRoutine = fitNotes.routines.first(where: {
            $0.name.lowercased() == query || $0.name.lowercased().contains(query)
        }) else { return errorOutcome(tool: "start_routine_today", message: "Routine not found") }
        let mvsPlan: TimeBudgetedMVSPlan?
        if let rawBudget = args["available_minutes"], rawBudget != .null {
            guard
                let minutes = exactWholeInt(from: rawBudget),
                (10 ... 120).contains(minutes)
            else {
                return errorOutcome(
                    tool: "start_routine_today",
                    message: "available_minutes must be an integer between 10 and 120."
                )
            }
            mvsPlan = TimeBudgetedMVSPlanner.plan(from: baseRoutine, availableMinutes: minutes)
        } else {
            mvsPlan = nil
        }
        let routine = mvsPlan?.routine ?? baseRoutine
        fitNotes.jumpToToday()
        fitNotes.startRoutine(
            routine,
            on: fitNotes.selectedDate,
            replaceExisting: mvsPlan != nil,
            isMinimumViableSession: mvsPlan != nil
        )
        var payload: [String: BYOKJSONValue] = ["ok": .bool(true), "loaded": .string(routine.name)]
        if let mvsPlan {
            payload["estimated_minutes"] = .number(Double(mvsPlan.estimatedMinutes))
            payload["working_sets"] = .number(Double(mvsPlan.totalWorkingSets))
            payload["recommended_rest_seconds"] = .number(Double(mvsPlan.recommendedRestSeconds))
        }
        return BYOKToolExecutionOutcome(
            output: .object(payload),
            actionRecord: CoachToolActionRecord(
                toolName: "start_routine_today",
                title: "Loaded \(routine.name)",
                detail: mvsPlan?.strategySummary ?? "Ready in Train tab",
                isMutation: true
            )
        )
    }
}
