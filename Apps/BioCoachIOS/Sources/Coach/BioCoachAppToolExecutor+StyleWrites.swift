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
            let setIndex = existingSession.sets.firstIndex(where: { $0.id == setID })
        else { return errorOutcome(tool: "delete_set", message: "Set not found") }
        let original = existingSession.sets[setIndex]
        do {
            try await trainingStore.coordinator.deleteDirectSet(sessionID: sID, setID: setID)
            onDataChanged()
            let snap = CoachSetUndoSnapshot(session: existingSession, set: original, index: setIndex)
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

    func toolSaveTrainingPreferences(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let args = call.arguments
        let previous = await loadTrainingStyleSafe()
        let category = args["category"]?.stringValue
            .flatMap(TrainingStylePreferences.Category.init(rawValue:))
        if args["category"] != nil, category == nil {
            return errorOutcome(
                tool: "save_training_preferences",
                message: "Choose an advertised training category."
            )
        }
        let current = previous.prescription(for: category)
        let updatedPreset = TrainingStylePreferences.Prescription(
            rir: args["preferred_rir"]?.intValue ?? current.rir,
            minReps: args["rep_range_min"]?.intValue ?? current.minReps,
            maxReps: args["rep_range_max"]?.intValue ?? current.maxReps,
            restSeconds: args["default_rest_seconds"]?.intValue ?? current.restSeconds
        )
        var categories = previous.categories ?? [:]
        if let category {
            categories[category] = updatedPreset
        }
        let global = category == nil ? updatedPreset : previous.prescription(for: nil)
        let updated = TrainingStylePreferences(
            preferredRIR: global.rir,
            repRangeMin: global.minReps,
            repRangeMax: global.maxReps,
            defaultRestSeconds: global.restSeconds,
            notes: args["notes"]?.stringValue ?? previous.notes,
            updatedAt: health.now(),
            categories: categories
        )
        do {
            try await styleRepository.save(updated)
            fitNotes.applyTrainingStyle(updated)
            return settingChange(
                call,
                title: "Saved training style",
                undo: encodeUndoPayload(
                    prefix: "restore_style", value: GuardedUndo(expected: updated, previous: previous)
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
