import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachToolCatalog {
    static let sessionMetadataTool = tool(
        "update_workout_session",
        "Log actual start and end times, session RPE, and notes for an existing Bio-Coach workout.",
        props: [
            "session_id": prop("string", "Session ID from get_workouts"),
            "started_at": prop("string", "Actual ISO timestamp with offset"),
            "ended_at": prop("string", "Actual ISO timestamp with offset"),
            "session_rpe": prop("integer", "Reported workout exertion from 0 to 10"),
            "notes": prop("string", "Session notes"),
        ],
        required: ["session_id"]
    )
}

extension BioCoachAppToolExecutor {
    private struct WorkoutMetadataUndo: Codable {
        let expected: WorkoutSession
        let previous: WorkoutSession
    }

    func writeWorkoutMetadata(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let args = call.arguments
        guard
            let id = args["session_id"]?.stringValue.flatMap(UUID.init(uuidString:)),
            let prior = trainingStore.state.history.first(where: { $0.id == id }),
            let start = args["started_at"].map({ appleHealthDate($0.stringValue) }) ?? prior.startedAt
        else { return errorOutcome(
            tool: call.name,
            message: "Provide a saved session UUID and valid timestamps."
        ) }
        let end = args["ended_at"].map { appleHealthDate($0.stringValue) } ?? prior.recordedEndAt
        guard
            args["ended_at"] == nil || end != nil,
            start <= health.now(), end.map({ $0 <= health.now() }) != false
        else { return errorOutcome(tool: call.name, message: "Use actual start and end times before now.") }
        do {
            let revised = try prior.replacingMetadata(
                start: start,
                end: end,
                rpe: args["session_rpe"]?.intValue ?? prior.sessionRPE,
                notes: args["notes"]?.stringValue ?? prior.sessionNotes
            )
            guard
                try await trainingStore.coordinator
                    .replaceSessionMetadata(expected: prior, updated: revised)
            else {
                return errorOutcome(
                    tool: call.name,
                    message: "Session is imported or has changed. Read it again."
                )
            }
            onDataChanged()
            return settingChange(call, title: "Updated workout session", undo: encodeUndoPayload(
                prefix: "restore_workout_metadata", value: WorkoutMetadataUndo(
                    expected: revised,
                    previous: prior
                )
            ))
        } catch { return errorOutcome(tool: call.name, message: "Could not save workout details.") }
    }

    func undoWorkoutMetadata(_ payload: String) async -> Bool {
        guard let undo: WorkoutMetadataUndo = decodeUndoPayload(base64: payload) else { return false }
        do {
            let changed = try await trainingStore.coordinator.replaceSessionMetadata(
                expected: undo.expected, updated: undo.previous
            )
            if changed {
                onDataChanged()
            }
            return changed
        } catch { return false }
    }
}
