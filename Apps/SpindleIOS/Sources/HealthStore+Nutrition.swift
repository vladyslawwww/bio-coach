import SpindleAnalytics
import SpindleDomain
import SpindlePersistence

extension HealthStore {
    func loadNutritionPlan() async {
        guard let nutritionRepository else { return }
        do {
            nutritionDailyGoals = try await nutritionRepository.loadDailyGoals()
            nutritionAgreement = try await nutritionRepository.loadTargetAgreement()
        } catch {
            bannerMessage = "Could not load your food goals."
        }
    }

    @discardableResult
    func saveNutritionAgreement(_ agreement: NutritionTargetAgreement?) async -> Bool {
        if let nutritionRepository {
            do {
                try await nutritionRepository.saveTargetAgreement(agreement)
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
                goals.caloriesKcal > 0, goals.proteinGrams.isFinite, goals.proteinGrams > 0,
                [goals.carbsGrams, goals.fatGrams].compactMap(\.self).allSatisfy({ $0.isFinite && $0 >= 0 })
            else { return false }
        }
        do {
            try await nutritionRepository?.saveDailyGoals(goals)
            nutritionDailyGoals = goals
            rebuildSnapshots()
            return true
        } catch {
            bannerMessage = "Could not save your daily nutrition goals."
            return false
        }
    }
}
