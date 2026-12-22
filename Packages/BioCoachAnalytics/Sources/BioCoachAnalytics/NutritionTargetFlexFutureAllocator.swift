import BioCoachDomain
import Foundation

enum NutritionTargetFlexFutureAllocator {
    static func allocate(
        agreement: NutritionTargetAgreement,
        inputs: NutritionTargetFlexWeekInputs
    ) -> NutritionDailyTargetFlexAllocation {
        let days = Double(inputs.futureIDs.count)
        let remainingCalories = agreement.weeklyCaloriesKcal - inputs.spentCalories
        let calorieTargets = distributeCalories(
            remaining: remainingCalories,
            count: inputs.futureIDs.count,
            agreement: agreement
        )
        let protein = min(
            agreement.maximumDailyTarget.proteinGrams,
            max(
                agreement.minimumDailyTarget.proteinGrams,
                (agreement.weeklyProteinGrams - inputs.spentProtein) / days
            )
        )
        var targets = inputs.targets
        var explanations: [String: String] = [:]
        for (index, id) in inputs.futureIDs.enumerated() {
            targets[id] = NutritionDailyTarget(caloriesKcal: calorieTargets[index], proteinGrams: protein)
            explanations[id] = "Adjusted to fit the approved weekly target within your daily bounds."
        }
        return NutritionDailyTargetFlexAllocation(
            targets: targets,
            explanations: explanations,
            unallocatedCaloriesKcal: remainingCalories - calorieTargets.reduce(0, +),
            unallocatedProteinGrams: agreement.weeklyProteinGrams - inputs.spentProtein - protein * days
        )
    }

    private static func distributeCalories(
        remaining: Int,
        count: Int,
        agreement: NutritionTargetAgreement
    ) -> [Int] {
        let raw = Double(remaining) / Double(count)
        let minimum = agreement.minimumDailyTarget.caloriesKcal
        let maximum = agreement.maximumDailyTarget.caloriesKcal
        guard raw >= Double(minimum), raw <= Double(maximum) else {
            let bounded = min(Double(maximum), max(Double(minimum), raw))
            return Array(repeating: Int(bounded.rounded()), count: count)
        }
        let base = Int(raw.rounded(.down))
        let extraDays = remaining - base * count
        return (0 ..< count).map { $0 < extraDays ? base + 1 : base }
    }
}
