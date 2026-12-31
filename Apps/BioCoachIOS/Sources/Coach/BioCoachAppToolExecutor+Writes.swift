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
        case "save_training_preferences": await toolSaveTrainingPreferences(call)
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
        let preferences = trainingStore.state.venuePreferences
        let venueID = args["gym_id"]?.stringValue ?? preferences.defaultVenueID
        let venue = preferences.venues.first { $0.id == venueID }
        let machineID = args["machine_id"]?.stringValue
        let machine = venue?.machines?.first { $0.id == machineID }
        guard args["gym_id"] == nil || venue != nil, machineID == nil || machine != nil else {
            return errorOutcome(
                tool: "log_set",
                message: "Choose an existing gym and machine from get_gym_profiles."
            )
        }
        do {
            let input = try DirectSetInput(
                exerciseName: name,
                exerciseID: machine?.exerciseID ?? args["exercise_id"]?.stringValue,
                loadKg: load,
                reps: reps,
                rir: args["rir"]?.intValue ?? style.preferredRIR,
                isWarmup: args["is_warmup"]?.boolValue ?? false,
                note: args["note"]?.stringValue,
                machineID: machineID,
                venueID: venueID,
                trainingDetails: setDetails(args, name: name, machine: machine, venue: venue)
            )
            let result = try await trainingStore.coordinator.logDirectSet(
                input,
                on: parseDay(args["date"]?.stringValue) ?? health.now(),
                calendar: health.calendar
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
}
