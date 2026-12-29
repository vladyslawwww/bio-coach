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
        let style = fitNotes.trainingStyle
        let items: [WorkoutRoutineExercise] = rawList.compactMap { entry in
            guard let obj = entry.objectValue, let exName = obj["name"]?.stringValue else { return nil }
            return WorkoutRoutineExercise(
                exerciseName: exName,
                defaultSets: obj["sets"]?.intValue ?? 3,
                defaultReps: obj["reps"]?.intValue ?? style.repRangeMax,
                defaultLoadKg: obj["load_kg"]?.doubleValue,
                restSeconds: obj["rest_seconds"]?.intValue ?? style.defaultRestSeconds,
                maximumReps: obj["max_reps"]?.intValue,
                targetRIR: obj["target_rir"]?.intValue
            )
        }
        guard !items.isEmpty else { return errorOutcome(tool: "save_routine", message: "No valid exercises") }
        let existingID = args["id"]?.stringValue.flatMap(UUID.init)
        let routine = WorkoutRoutine(
            id: existingID ?? UUID(),
            name: name,
            exercises: items,
            notes: args["notes"]?.stringValue,
            updatedAt: Date()
        )
        await fitNotes.saveRoutine(routine)
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true), "id": .string(routine.id.uuidString)]),
            actionRecord: CoachToolActionRecord(
                toolName: "save_routine",
                title: "Saved routine \(routine.name)",
                detail: "\(items.count) exercises",
                isMutation: true,
                undoPayload: existingID == nil ? "delete_routine:\(routine.id.uuidString)" : nil
            )
        )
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
        guard let routine = fitNotes.routines.first(where: {
            $0.name.lowercased() == query || $0.name.lowercased().contains(query)
        }) else { return errorOutcome(tool: "start_routine_today", message: "Routine not found") }
        fitNotes.jumpToToday()
        fitNotes.startRoutine(routine, on: fitNotes.selectedDate)
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true), "loaded": .string(routine.name)]),
            actionRecord: CoachToolActionRecord(
                toolName: "start_routine_today",
                title: "Loaded \(routine.name)",
                detail: "Ready in Train tab",
                isMutation: true
            )
        )
    }
}
