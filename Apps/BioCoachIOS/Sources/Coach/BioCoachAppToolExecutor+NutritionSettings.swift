import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachToolCatalog {
    static let nutritionSettingsTool = tool(
        "set_nutrition_targets",
        "Set or clear the weekly nutrition agreement used to calculate daily calorie and protein targets.",
        props: [
            "week_start": prop("string", "Local date YYYY-MM-DD. Defaults to the start of this week."),
            "weekly_calories": prop("integer", "Total weekly kcal."),
            "weekly_protein_g": prop("number", "Total weekly protein in grams."),
            "minimum_daily_calories": prop("integer", "Minimum daily kcal."),
            "maximum_daily_calories": prop("integer", "Maximum daily kcal."),
            "minimum_daily_protein_g": prop("number", "Minimum daily protein in grams."),
            "maximum_daily_protein_g": prop("number", "Maximum daily protein in grams."),
            "clear": prop("boolean", "Clear the existing weekly agreement."),
        ]
    )
}

extension BioCoachAppToolExecutor {
    private struct NutritionAgreementUndo: Codable {
        let agreement: NutritionTargetAgreement?
    }

    func writeNutritionTargets(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let previous = health.nutritionAgreement
        do {
            let next = if call.arguments["clear"]?.boolValue == true {
                nil as NutritionTargetAgreement?
            } else {
                try nutritionAgreement(call.arguments)
            }
            guard await health.saveNutritionAgreement(next) else {
                return errorOutcome(tool: call.name, message: "Could not save your weekly targets.")
            }
            return settingChange(
                call,
                title: "Updated weekly nutrition targets",
                undo: encodeUndoPayload(prefix: "restore_nutrition_targets", value: NutritionAgreementUndo(
                    agreement: previous
                ))
            )
        } catch {
            return errorOutcome(
                tool: call.name,
                message: "Provide valid weekly totals and minimum and maximum daily targets."
            )
        }
    }

    func undoNutritionTargets(_ payload: String) async -> Bool {
        guard let undo: NutritionAgreementUndo = decodeUndoPayload(base64: payload) else { return false }
        return await health.saveNutritionAgreement(undo.agreement)
    }

    private func nutritionAgreement(_ args: [String: BYOKJSONValue]) throws -> NutritionTargetAgreement {
        let start = args["week_start"].map { appleHealthDate($0.stringValue) }
            ?? health.calendar.dateInterval(of: .weekOfYear, for: health.now())?.start
        guard
            let start,
            let calories = args["weekly_calories"]?.intValue,
            let protein = args["weekly_protein_g"]?.doubleValue,
            let minCalories = args["minimum_daily_calories"]?.intValue,
            let maxCalories = args["maximum_daily_calories"]?.intValue,
            let minProtein = args["minimum_daily_protein_g"]?.doubleValue,
            let maxProtein = args["maximum_daily_protein_g"]?.doubleValue
        else { throw DomainValidationError.invalidNutritionTargetAgreement }
        return try NutritionTargetAgreement(
            weekStart: health.calendar.startOfDay(for: start),
            weeklyCaloriesKcal: calories,
            weeklyProteinGrams: protein,
            minimumDailyTarget: NutritionDailyTarget(caloriesKcal: minCalories, proteinGrams: minProtein),
            maximumDailyTarget: NutritionDailyTarget(caloriesKcal: maxCalories, proteinGrams: maxProtein)
        )
    }
}
