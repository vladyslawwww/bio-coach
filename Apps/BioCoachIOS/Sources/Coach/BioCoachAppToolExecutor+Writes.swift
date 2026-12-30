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
        if let result = await executeProgressTool(call) {
            return result
        }
        if let result = await executeDailyRoutineWriteTool(call) {
            return result
        }
        return errorOutcome(tool: call.name, message: "Unknown tool \(call.name)")
    }

    private func executeSetWriteTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "log_set": await toolLogSet(call.arguments)
        case "edit_set": await toolEditSet(call.arguments)
        case "delete_set": await toolDeleteSet(call.arguments)
        case "save_training_preferences": await toolSaveTrainingPreferences(call.arguments)
        default: nil
        }
    }

    private func toolLogSet(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard
            let name = args["exercise"]?.stringValue,
            let load = args["load_kg"]?.doubleValue,
            let reps = args["reps"]?.intValue
        else { return errorOutcome(tool: "log_set", message: "Missing exercise, load_kg, or reps") }
        let style = await loadTrainingStyleSafe()
        let input = DirectSetInput(
            exerciseName: name,
            loadKg: load,
            reps: reps,
            rir: args["rir"]?.intValue ?? style.preferredRIR,
            isWarmup: args["is_warmup"]?.boolValue ?? false,
            note: args["note"]?.stringValue
        )
        do {
            let result = try await trainingStore.coordinator.logDirectSet(
                input,
                on: parseDay(args["date"]?.stringValue) ?? Date()
            )
            return buildLogSetSuccess(name: name, load: load, reps: reps, result: result)
        } catch {
            return errorOutcome(tool: "log_set", message: "Invalid set parameters")
        }
    }

    private func buildLogSetSuccess(
        name: String,
        load: Double,
        reps: Int,
        result: (session: WorkoutSession, set: ExerciseSetLog)
    ) -> BYOKToolExecutionOutcome {
        let badges = ExerciseProgressAnalytics.prBadges(
            for: result.set,
            in: trainingStore.state.history,
            excludingSessionID: result.session.id,
            priorTo: result.session.startedAt,
            priorSameSessionSets: result.session.sets.filter { $0.id != result.set.id }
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
    }

    private func toolEditSet(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard
            let sID = args["session_id"]?.stringValue.flatMap(UUID.init),
            let setID = args["set_id"]?.stringValue.flatMap(UUID.init),
            let load = args["load_kg"]?.doubleValue,
            let reps = args["reps"]?.intValue
        else { return errorOutcome(tool: "edit_set", message: "Invalid edit_set arguments") }
        guard
            let session = trainingStore.state.history.first(where: { $0.id == sID }),
            let original = session.sets.first(where: { $0.id == setID })
        else { return errorOutcome(tool: "edit_set", message: "Set not found") }
        let input = buildEditInput(original: original, args: args, load: load, reps: reps)
        do {
            guard try await trainingStore.coordinator.updateDirectSet(
                sessionID: sID,
                setID: setID,
                input: input
            ) != nil else { return errorOutcome(tool: "edit_set", message: "Set not found") }
            onDataChanged()
            let snap = CoachSetUndoSnapshot(session: session, set: original)
            let loadText = load.formatted(.number.precision(.fractionLength(0 ... 2)))
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "edit_set",
                    title: "Updated \(original.exerciseName)",
                    detail: "\(loadText) kg × \(reps)",
                    isMutation: true,
                    undoPayload: encodeUndoPayload(prefix: "restore_set", value: snap)
                )
            )
        } catch {
            return errorOutcome(tool: "edit_set", message: "Could not update set")
        }
    }

    private func buildEditInput(
        original: ExerciseSetLog,
        args: [String: BYOKJSONValue],
        load: Double,
        reps: Int
    ) -> DirectSetInput {
        DirectSetInput(
            exerciseName: original.exerciseName,
            exerciseID: original.exerciseID,
            loadKg: load,
            reps: reps,
            rir: args["rir"]?.intValue ?? original.rir,
            mindMuscleConnection: original.mindMuscleConnection,
            perceivedTension: original.perceivedTension,
            isWarmup: args["is_warmup"]?.boolValue ?? original.isWarmup,
            note: args["note"]?.stringValue ?? original.note
        )
    }
}
