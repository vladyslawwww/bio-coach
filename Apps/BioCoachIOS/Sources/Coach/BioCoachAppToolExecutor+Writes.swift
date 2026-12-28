import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import Foundation

extension BioCoachAppToolExecutor {
    func executeWriteTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        if let result = await executeSetWriteTool(call) {
            return result
        }
        if let result = await executeRoutineWriteTool(call) {
            return result
        }
        if let result = await executeScheduleWriteTool(call) {
            return result
        }
        if let result = await executeHealthWriteTool(call) {
            return result
        }
        return errorOutcome(tool: call.name, message: "Unknown tool \(call.name)")
    }

    private func executeSetWriteTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "log_set": await toolLogSet(call.arguments)
        case "edit_set": await toolEditSet(call.arguments)
        case "delete_set": await toolDeleteSet(call.arguments)
        default: nil
        }
    }

    private func toolLogSet(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard
            let name = args["exercise"]?.stringValue,
            let load = args["load_kg"]?.doubleValue,
            let reps = args["reps"]?.intValue
        else { return errorOutcome(tool: "log_set", message: "Missing exercise, load_kg, or reps") }
        let date = parseDay(args["date"]?.stringValue) ?? Date()
        let input = DirectSetInput(
            exerciseName: name,
            loadKg: load,
            reps: reps,
            rir: args["rir"]?.intValue ?? 2,
            isWarmup: args["is_warmup"]?.boolValue ?? false,
            note: args["note"]?.stringValue
        )
        do {
            let result = try await trainingStore.coordinator.logDirectSet(input, on: date)
            let badges = ExerciseProgressAnalytics.prBadges(
                for: result.set,
                in: trainingStore.state.history,
                excludingSessionID: result.session.id,
                priorTo: result.session.startedAt
            )
            onDataChanged()
            let undo = "delete_set:\(result.session.id.uuidString):\(result.set.id.uuidString)"
            let loadText = load.formatted(.number.precision(.fractionLength(0 ... 2)))
            return BYOKToolExecutionOutcome(
                output: .object([
                    "ok": .bool(true),
                    "session_id": .string(result.session.id.uuidString),
                    "set_id": .string(result.set.id.uuidString),
                    "pr_badges": .array(badges.map { .string($0.shortLabel) }),
                ]),
                actionRecord: CoachToolActionRecord(
                    toolName: "log_set",
                    title: "Logged \(name)",
                    detail: "\(loadText) kg × \(reps)",
                    isMutation: true,
                    undoPayload: undo
                )
            )
        } catch {
            return errorOutcome(tool: "log_set", message: "Invalid set parameters")
        }
    }

    private func toolEditSet(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard
            let sID = args["session_id"]?.stringValue.flatMap(UUID.init),
            let setID = args["set_id"]?.stringValue.flatMap(UUID.init),
            let load = args["load_kg"]?.doubleValue,
            let reps = args["reps"]?.intValue
        else { return errorOutcome(tool: "edit_set", message: "Invalid edit_set arguments") }
        let input = DirectSetInput(
            exerciseName: "Set",
            loadKg: load,
            reps: reps,
            rir: args["rir"]?.intValue ?? 2,
            isWarmup: args["is_warmup"]?.boolValue ?? false,
            note: args["note"]?.stringValue
        )
        do {
            let updated = try await trainingStore.coordinator.updateDirectSet(
                sessionID: sID,
                setID: setID,
                input: input
            )
            guard updated != nil else { return errorOutcome(tool: "edit_set", message: "Set not found") }
            onDataChanged()
            let loadText = load.formatted(.number.precision(.fractionLength(0 ... 2)))
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "edit_set",
                    title: "Updated set",
                    detail: "\(loadText) kg × \(reps)",
                    isMutation: true
                )
            )
        } catch {
            return errorOutcome(tool: "edit_set", message: "Could not update set")
        }
    }

    private func toolDeleteSet(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard
            let sID = args["session_id"]?.stringValue.flatMap(UUID.init),
            let setID = args["set_id"]?.stringValue.flatMap(UUID.init)
        else { return errorOutcome(tool: "delete_set", message: "Invalid session_id or set_id") }
        do {
            try await trainingStore.coordinator.deleteDirectSet(sessionID: sID, setID: setID)
            onDataChanged()
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "delete_set",
                    title: "Deleted set",
                    detail: "Removed from workout log",
                    isMutation: true
                )
            )
        } catch {
            return errorOutcome(tool: "delete_set", message: "Could not delete set")
        }
    }
}
