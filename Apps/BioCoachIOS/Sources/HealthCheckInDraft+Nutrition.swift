import BioCoachDomain
import Foundation

extension HealthCheckInDraft {
    func makeManualNutrition(target: NutritionDailyTarget? = nil) -> DailyNutrition? {
        let calories = parseNonNegativeInt(caloriesText)
        let protein = parseNonNegativeDouble(proteinText)
        let carbs = parseNonNegativeDouble(carbsText)
        let fat = parseNonNegativeDouble(fatText)

        guard calories != nil || protein != nil || carbs != nil || fat != nil else {
            return nil
        }

        return DailyNutrition(
            caloriesKcal: calories ?? 0,
            proteinGrams: protein ?? 0,
            carbsGrams: carbs ?? 0,
            fatGrams: fat ?? 0,
            targetCaloriesKcal: target?.caloriesKcal ?? NutritionDailyTarget.standard.caloriesKcal,
            targetProteinGrams: target?.proteinGrams ?? NutritionDailyTarget.standard.proteinGrams,
            source: .manualEntry,
            reportedFields: [
                calories.map { _ in NutritionField.calories },
                protein.map { _ in NutritionField.protein },
                carbs.map { _ in NutritionField.carbohydrates },
                fat.map { _ in NutritionField.fat },
            ].compactMap(\.self).reduce(into: Set<NutritionField>()) { $0.insert($1) },
            isPartialDay: isPartialNutritionDay
        )
    }
}
