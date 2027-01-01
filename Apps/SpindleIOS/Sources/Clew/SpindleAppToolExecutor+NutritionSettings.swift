import Foundation
import SpindleClew
import SpindleDomain

extension SpindleAppToolExecutor {
    func readNutritionGoals(_ call: BYOKToolCall) -> BYOKToolExecutionOutcome {
        BYOKToolExecutionOutcome(
            output: .object(nutritionGoalJSON()),
            actionRecord: ClewToolActionRecord(
                toolName: call.name,
                title: "Read nutrition goals",
                detail: ""
            )
        )
    }

    func nutritionGoalJSON() -> [String: BYOKJSONValue] {
        func encode(_ target: NutritionDailyTarget?) -> BYOKJSONValue {
            guard let target else { return .null }
            return .object([
                "calories_kcal": .number(Double(target.caloriesKcal)),
                "protein_g": .number(target.proteinGrams),
                "carbs_g": target.carbsGrams.map(BYOKJSONValue.number) ?? .null,
                "fat_g": target.fatGrams.map(BYOKJSONValue.number) ?? .null,
            ])
        }
        return [
            "daily": encode(health.configuredNutritionTarget),
            "today": encode(health.todayNutritionTarget),
            "custom_daily_goals": .bool(health.nutritionDailyGoals != nil),
            // What the weekly plan cannot fit into the days left. Negative means over.
            "week_unallocated_kcal": health.nutritionFlex
                .map { .number(Double($0.unallocatedCaloriesKcal)) } ?? .null,
            "week_unallocated_protein_g": health.nutritionFlex
                .map { .number($0.unallocatedProteinGrams.rounded()) } ?? .null,
        ]
    }

    func writeDailyNutritionGoals(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        guard
            let calories = call.arguments["calories_kcal"]?.intValue,
            let protein = call.arguments["protein_g"]?.doubleValue,
            ["carbs_g", "fat_g"].compactMap({ call.arguments[$0] })
                .allSatisfy({ $0 == .null || $0.doubleValue != nil })
        else { return errorOutcome(tool: call.name, message: "Provide daily calories and protein.") }
        if let refusal = HealthStore.refusal(ofCalories: calories) {
            return errorOutcome(tool: call.name, message: refusal)
        }
        let previous = health.nutritionDailyGoals
        let target = NutritionDailyTarget(
            caloriesKcal: calories,
            proteinGrams: protein,
            carbsGrams: call.arguments["carbs_g"].map(\.doubleValue) ?? previous?.carbsGrams,
            fatGrams: call.arguments["fat_g"].map(\.doubleValue) ?? previous?.fatGrams
        )
        guard await health.saveDailyNutritionGoals(target) else {
            return errorOutcome(tool: call.name, message: "Could not save daily nutrition goals.")
        }
        return settingChange(call, title: "Updated daily nutrition goals", undo: encodeUndoPayload(
            prefix: "restore_daily_nutrition_goals",
            value: GuardedUndo(expected: target, previous: previous)
        ))
    }

    func undoDailyNutritionGoals(_ payload: String) async -> Bool {
        guard
            let undo: GuardedUndo<NutritionDailyTarget> = decodeUndoPayload(base64: payload),
            undo.applies(to: health.nutritionDailyGoals)
        else { return false }
        return await health.saveDailyNutritionGoals(undo.previous)
    }

    func writeNutritionTargets(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let previous = health.nutritionAgreement
        do {
            let next = if call.arguments["clear"]?.boolValue == true {
                nil as NutritionTargetAgreement?
            } else {
                try nutritionAgreement(call.arguments)
            }
            if let refusal = (next?.minimumDailyTarget.caloriesKcal).flatMap(HealthStore.refusal) {
                return errorOutcome(tool: call.name, message: refusal)
            }
            guard await health.saveNutritionAgreement(next) else {
                return errorOutcome(tool: call.name, message: "Could not save your weekly targets.")
            }
            return settingChange(
                call,
                title: "Updated weekly nutrition targets",
                undo: encodeUndoPayload(prefix: "restore_nutrition_targets", value: GuardedUndo(
                    expected: next, previous: previous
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
        guard
            let undo: GuardedUndo<NutritionTargetAgreement> = decodeUndoPayload(base64: payload),
            undo.applies(to: health.nutritionAgreement)
        else { return false }
        return await health.saveNutritionAgreement(undo.previous)
    }

    private func nutritionAgreement(_ args: [String: BYOKJSONValue]) throws -> NutritionTargetAgreement {
        let start = args["week_start"].map { appleHealthDate($0.stringValue) }
            ?? health.calendar.dateInterval(of: .weekOfYear, for: health.now())?.start
        guard
            let start,
            let calories = args["weekly_calories"]?.intValue,
            let protein = args["weekly_protein_g"]?.doubleValue,
            ["minimum_daily_calories", "maximum_daily_calories"].allSatisfy({
                args[$0] == nil || args[$0]?.intValue != nil
            }),
            ["minimum_daily_protein_g", "maximum_daily_protein_g"].allSatisfy({
                args[$0] == nil || args[$0]?.doubleValue != nil
            })
        else { throw DomainValidationError.invalidNutritionTargetAgreement }
        let dailyCalories = Int((Double(calories) / 7).rounded())
        let dailyProtein = protein / 7
        let minCalories = args["minimum_daily_calories"]?.intValue ?? dailyCalories
        let maxCalories = args["maximum_daily_calories"]?.intValue ?? dailyCalories
        let minProtein = args["minimum_daily_protein_g"]?.doubleValue ?? dailyProtein
        let maxProtein = args["maximum_daily_protein_g"]?.doubleValue ?? dailyProtein
        return try NutritionTargetAgreement(
            weekStart: health.calendar.startOfDay(for: start),
            weeklyCaloriesKcal: calories,
            weeklyProteinGrams: protein,
            minimumDailyTarget: NutritionDailyTarget(caloriesKcal: minCalories, proteinGrams: minProtein),
            maximumDailyTarget: NutritionDailyTarget(caloriesKcal: maxCalories, proteinGrams: maxProtein)
        )
    }
}
