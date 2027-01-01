import SpindleAnalytics
import SpindleDomain
import SpindlePersistence

extension HealthStore {
    func loadNutritionPlan() async {
        guard let nutritionGoalRepository else {
            hasLoadedFoodGoals = true
            return
        }
        do {
            nutritionDailyGoals = try await nutritionGoalRepository.loadDailyGoals()
            nutritionAgreement = try await nutritionGoalRepository.loadTargetAgreement()
            hasLoadedFoodGoals = true
        } catch {
            bannerMessage = "Could not load your food goals."
        }
    }

    /// Nil when the food is enough. Every way to set food goals goes through this.
    static func refusal(ofCalories kcal: Int) -> String? {
        kcal >= Int(GoalPlan.minimumKcal) ? nil
            : "Calories cannot go under \(Int(GoalPlan.minimumKcal).formatted()) a day. "
            + "Eating less than that needs a doctor."
    }

    @discardableResult
    func saveNutritionAgreement(_ agreement: NutritionTargetAgreement?) async -> Bool {
        if let agreement, Self.refusal(ofCalories: agreement.minimumDailyTarget.caloriesKcal) != nil {
            return false
        }
        if let nutritionGoalRepository {
            do {
                try await nutritionGoalRepository.saveTargetAgreement(agreement)
            } catch {
                bannerMessage = "Could not save your weekly nutrition targets."
                return false
            }
        }
        nutritionAgreement = agreement
        rebuildSnapshots()
        return true
    }

    func saveDailyNutritionGoals(_ goals: NutritionDailyTarget?) async -> Bool {
        if let goals {
            guard
                Self.refusal(ofCalories: goals.caloriesKcal) == nil, goals.proteinGrams.isFinite,
                goals.proteinGrams > 0,
                [goals.carbsGrams, goals.fatGrams].compactMap(\.self).allSatisfy({ $0.isFinite && $0 >= 0 })
            else { return false }
        }
        do {
            try await nutritionGoalRepository?.saveDailyGoals(goals)
            nutritionDailyGoals = goals
            rebuildSnapshots()
            return true
        } catch {
            bannerMessage = "Could not save your daily nutrition goals."
            return false
        }
    }
}
