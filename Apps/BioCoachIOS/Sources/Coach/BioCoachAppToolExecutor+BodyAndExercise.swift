import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func toolLogNutrition(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        if let cal = args["calories"]?.intValue {
            health.draft.caloriesText = "\(max(0, cal))"
        }
        if let pro = args["protein_g"]?.doubleValue {
            health.draft.proteinText = String(
                format: "%.0f",
                max(0, pro)
            )
        }
        if let carbs = args["carbs_g"]?.doubleValue {
            health.draft.carbsText = String(
                format: "%.0f",
                max(0, carbs)
            )
        }
        if let fat = args["fat_g"]?.doubleValue {
            health.draft.fatText = String(format: "%.0f", max(0, fat))
        }
        guard await health.saveCheckIn() else {
            return errorOutcome(tool: "log_nutrition", message: "Could not save nutrition")
        }
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true)]),
            actionRecord: CoachToolActionRecord(
                toolName: "log_nutrition",
                title: "Logged nutrition",
                detail: "\(health.draft.caloriesText) kcal · \(health.draft.proteinText) g protein",
                isMutation: true
            )
        )
    }

    func toolRemoveExercise(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        guard let exerciseName = args["exercise"]?.stringValue, !exerciseName.isEmpty else {
            return errorOutcome(tool: "remove_exercise", message: "Exercise name is required")
        }
        let targetDate: Date
        if let rawDate = args["date"]?.stringValue, !rawDate.isEmpty {
            guard let parsed = parseDay(rawDate) else {
                return errorOutcome(tool: "remove_exercise", message: "Invalid date format; use YYYY-MM-DD")
            }
            targetDate = parsed
        } else {
            targetDate = fitNotes.selectedDate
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
        let undo = result.removedRecords.isEmpty
            ? nil
            : encodeUndoPayload(prefix: "restore_deleted_exercise", value: result.removedRecords)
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

    func toolLogBodyWeight(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let kg = args["weight_kg"]?.doubleValue.flatMap { ($0 > 20 && $0 < 350) ? $0 : nil }
        let bf = args["body_fat_percent"]?.doubleValue.flatMap { ($0 > 2 && $0 < 70) ? $0 : nil }
        let waist = args["waist_cm"]?.doubleValue.flatMap { ($0 > 35 && $0 < 220) ? $0 : nil }
        let hip = args["hip_cm"]?.doubleValue.flatMap { ($0 > 45 && $0 < 240) ? $0 : nil }
        guard kg != nil || bf != nil || waist != nil || hip != nil else {
            return errorOutcome(
                tool: "log_body_weight",
                message: "Provide weight_kg, body_fat_percent, waist_cm, or hip_cm"
            )
        }
        let entry = MeasurementEntryDraft(
            id: UUID(),
            date: Date(),
            weight: kg,
            bodyFatPercent: bf,
            waist: waist,
            hip: hip,
            appleHealthWeight: nil,
            photoIDs: [],
            skippedPhoto: true
        )
        guard await measurements.saveCheckIn(entry) else {
            return errorOutcome(tool: "log_body_weight", message: "Could not save body metrics")
        }
        let summary = kg.map { String(format: "%.1f kg", $0) }
            ?? bf.map { String(format: "%.1f%% BF", $0) }
            ?? waist.map { String(format: "%.1f cm waist", $0) }
            ?? "Body metrics"
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true)]),
            actionRecord: CoachToolActionRecord(
                toolName: "log_body_weight",
                title: "Logged body metrics",
                detail: summary,
                isMutation: true
            )
        )
    }
}
