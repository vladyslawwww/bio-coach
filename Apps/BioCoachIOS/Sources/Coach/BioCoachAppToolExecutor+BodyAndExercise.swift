import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

struct DailyCheckInUndoSnapshot: Codable, Equatable, Sendable {
    let dayID: String
    let previousManual: DailyHealthSnapshot?
}

extension BioCoachAppToolExecutor {
    func toolRemoveExercise(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard let exerciseName = args["exercise"]?.stringValue, !exerciseName.isEmpty else {
            return errorOutcome(tool: "remove_exercise", message: "Exercise name is required")
        }
        guard let targetDate = resolveRemovalTargetDate(args) else {
            return errorOutcome(tool: "remove_exercise", message: "Invalid date format; use YYYY-MM-DD")
        }
        let groups = fitNotes.dayGroups(for: targetDate, history: trainingStore.state.history)
        guard let group = groups.first(where: {
            $0.exerciseName.caseInsensitiveCompare(exerciseName) == .orderedSame
        }) else {
            return errorOutcome(tool: "remove_exercise", message: "Exercise not found on that day")
        }
        let result = await fitNotes.removeExerciseGroup(
            group,
            on: targetDate,
            in: trainingStore,
            onWorkoutSaved: onDataChanged
        )
        guard result.succeeded else {
            return errorOutcome(tool: "remove_exercise", message: "Could not remove exercise sets")
        }
        let snap = RemovedExerciseUndoSnapshot(
            date: targetDate,
            records: result.removedRecords,
            queuedItems: result.removedQueued
        )
        let hasUndo = !result.removedRecords.isEmpty || !result.removedQueued.isEmpty
        let undo = hasUndo ? encodeUndoPayload(prefix: "restore_deleted_exercise", value: snap) : nil
        let count = result.removedRecords.count
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true), "removed_sets": .number(Double(count))]),
            actionRecord: CoachToolActionRecord(
                toolName: "remove_exercise",
                title: "Removed \(group.exerciseName)",
                detail: "\(count) set\(count == 1 ? "" : "s") removed",
                isMutation: true,
                undoPayload: undo
            )
        )
    }

    private func resolveRemovalTargetDate(_ args: [String: BYOKJSONValue]) -> Date? {
        guard let rawDate = args["date"]?.stringValue, !rawDate.isEmpty else {
            return fitNotes.selectedDate
        }
        return parseDay(rawDate)
    }
}
