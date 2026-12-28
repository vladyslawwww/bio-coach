import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func toolDeleteSet(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard
            let sID = args["session_id"]?.stringValue.flatMap(UUID.init),
            let setID = args["set_id"]?.stringValue.flatMap(UUID.init)
        else { return errorOutcome(tool: "delete_set", message: "Invalid session_id or set_id") }
        guard
            let existingSession = trainingStore.state.history.first(where: { $0.id == sID }),
            let original = existingSession.sets.first(where: { $0.id == setID })
        else { return errorOutcome(tool: "delete_set", message: "Set not found") }
        do {
            try await trainingStore.coordinator.deleteDirectSet(sessionID: sID, setID: setID)
            onDataChanged()
            let snap = CoachSetUndoSnapshot(
                sessionID: sID,
                startedAt: existingSession.startedAt,
                set: original
            )
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "delete_set",
                    title: "Deleted \(original.exerciseName)",
                    detail: "Removed from workout log",
                    isMutation: true,
                    undoPayload: encodeUndoPayload(prefix: "restore_deleted_set", value: snap)
                )
            )
        } catch {
            return errorOutcome(tool: "delete_set", message: "Could not delete set")
        }
    }

    func toolSaveTrainingPreferences(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let previous = await loadTrainingStyleSafe()
        let updated = TrainingStylePreferences(
            preferredRIR: args["preferred_rir"]?.intValue ?? previous.preferredRIR,
            repRangeMin: args["rep_range_min"]?.intValue ?? previous.repRangeMin,
            repRangeMax: args["rep_range_max"]?.intValue ?? previous.repRangeMax,
            defaultRestSeconds: args["default_rest_seconds"]?.intValue ?? previous.defaultRestSeconds,
            notes: args["notes"]?.stringValue ?? previous.notes,
            updatedAt: Date()
        )
        do {
            try await styleRepository.save(updated)
            fitNotes.applyTrainingStyle(updated)
            let undo = encodeUndoPayload(prefix: "restore_style", value: previous)
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "summary": .string(updated.summaryText)]),
                actionRecord: CoachToolActionRecord(
                    toolName: "save_training_preferences",
                    title: "Saved training style",
                    detail: updated.summaryText,
                    isMutation: true,
                    undoPayload: undo
                )
            )
        } catch {
            return errorOutcome(tool: "save_training_preferences", message: "Could not save training style")
        }
    }

    func encodeUndoPayload(prefix: String, value: some Encodable) -> String? {
        do {
            let data = try JSONEncoder().encode(value)
            return "\(prefix):\(data.base64EncodedString())"
        } catch {
            return nil
        }
    }
}
