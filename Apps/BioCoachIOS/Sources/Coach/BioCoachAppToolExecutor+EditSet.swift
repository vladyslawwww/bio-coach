import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import Foundation

extension BioCoachAppToolExecutor {
    func toolEditSet(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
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
        do {
            let input = try buildEditInput(original: original, args: args, load: load, reps: reps)
            guard let revised = try await trainingStore.coordinator.updateDirectSet(
                sessionID: sID,
                setID: setID,
                input: input
            ) else { return errorOutcome(tool: "edit_set", message: "Set not found") }
            onDataChanged()
            let snap = CoachSetUndoSnapshot(
                session: session, set: original, expected: revised.sets.first { $0.id == setID }
            )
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

    func buildEditInput(
        original: ExerciseSetLog,
        args: [String: BYOKJSONValue],
        load: Double,
        reps: Int
    ) throws -> DirectSetInput {
        try DirectSetInput(
            exerciseName: original.exerciseName,
            exerciseID: original.exerciseID,
            loadKg: load,
            reps: reps,
            rir: args["rir"]?.intValue ?? original.rir,
            mindMuscleConnection: original.mindMuscleConnection,
            perceivedTension: original.perceivedTension,
            isWarmup: args["is_warmup"]?.boolValue ?? original.isWarmup,
            note: args["note"]?.stringValue ?? original.note,
            trainingDetails: setDetails(args, name: original.exerciseName, prior: original.trainingDetails)
        )
    }
}
