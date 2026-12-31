import BioCoachDomain
import Foundation
import Testing

@Suite("Health metric boundaries")
struct HealthMetricBoundaryTests {
    @Test("A target agreement allows its maximum protein target to equal its minimum")
    func equalProteinBoundsAreValid() throws {
        let proteinTarget = NutritionDailyTarget(caloriesKcal: 1800, proteinGrams: 120)

        let agreement = try NutritionTargetAgreement(
            weekStart: Date(timeIntervalSince1970: 1_800_000_000),
            weeklyCaloriesKcal: 12600,
            weeklyProteinGrams: 840,
            minimumDailyTarget: proteinTarget,
            maximumDailyTarget: proteinTarget
        )

        #expect(agreement.minimumDailyTarget == agreement.maximumDailyTarget)
    }

    @Test(arguments: [0.0, -1.0, Double.nan, Double.infinity])
    func agreementRejectsInvalidProtein(_ protein: Double) {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let valid = NutritionDailyTarget(caloriesKcal: 1800, proteinGrams: 120)
        #expect(throws: DomainValidationError.invalidNutritionTargetAgreement) {
            try NutritionTargetAgreement(
                weekStart: start,
                weeklyCaloriesKcal: 12600,
                weeklyProteinGrams: protein,
                minimumDailyTarget: valid,
                maximumDailyTarget: valid
            )
        }
        #expect(throws: DomainValidationError.invalidNutritionTargetAgreement) {
            try NutritionTargetAgreement(
                weekStart: start,
                weeklyCaloriesKcal: 12600,
                weeklyProteinGrams: 840,
                minimumDailyTarget: NutritionDailyTarget(caloriesKcal: 1800, proteinGrams: protein),
                maximumDailyTarget: valid
            )
        }
    }

    @Test("A target agreement needs calories above zero", arguments: [0, -1])
    func agreementRejectsMissingCalories(_ calories: Int) {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let valid = NutritionDailyTarget(caloriesKcal: 1800, proteinGrams: 120)
        #expect(throws: DomainValidationError.invalidNutritionTargetAgreement) {
            try NutritionTargetAgreement(
                weekStart: start,
                weeklyCaloriesKcal: calories,
                weeklyProteinGrams: 840,
                minimumDailyTarget: valid,
                maximumDailyTarget: valid
            )
        }
        #expect(throws: DomainValidationError.invalidNutritionTargetAgreement) {
            try NutritionTargetAgreement(
                weekStart: start,
                weeklyCaloriesKcal: 12600,
                weeklyProteinGrams: 840,
                minimumDailyTarget: NutritionDailyTarget(caloriesKcal: calories, proteinGrams: 120),
                maximumDailyTarget: valid
            )
        }
    }

    @Test("Training style ignores whitespace-only notes and keeps equal rep bounds")
    func trainingStyleNormalizesNotesAndRepBounds() {
        let preferences = TrainingStylePreferences(
            preferredRIR: 2,
            repRangeMin: 12,
            repRangeMax: 8,
            defaultRestSeconds: 90,
            notes: "   "
        )
        #expect(preferences.notes == nil)
        #expect(preferences.repRangeMin == 12)
        #expect(preferences.repRangeMax == 12)
    }

    @Test("A water intake log rejects a zero amount")
    func zeroWaterAmountIsRejected() {
        #expect(throws: DomainValidationError.nonPositiveAmount(0)) {
            try WaterIntakeLog(
                amountMillilitres: 0,
                loggedAt: Date(timeIntervalSince1970: 1_800_000_000),
                entryKind: .customAmount
            )
        }
    }
}
