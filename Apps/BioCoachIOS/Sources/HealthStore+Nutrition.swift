import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence

extension HealthStore {
    func loadNutritionPlan() async {
        guard let nutritionRepository else { return }
        do {
            nutritionAgreement = try await nutritionRepository.loadTargetAgreement()
            reviewedNutritionDayIDs = try await nutritionRepository.reviewedDayIDs()
            lockedNutritionTargets = try await nutritionRepository.lockedTargets()
        } catch {
            bannerMessage = "Could not load nutrition review settings."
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
        return true
    }

    func reviewTodayNutrition() async {
        let target = todayNutritionTarget
        if let nutritionRepository {
            do {
                reviewedNutritionDayIDs = try await nutritionRepository.reviewDay(
                    id: currentDayId,
                    target: target
                )
                if let target {
                    lockedNutritionTargets[currentDayId] = target
                }
                return
            } catch {
                bannerMessage = "Could not save this nutrition review."
                return
            }
        }
        reviewedNutritionDayIDs.insert(currentDayId)
        if let target {
            lockedNutritionTargets[currentDayId] = target
        }
    }
}
