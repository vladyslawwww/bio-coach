import BioCoachDomain
import Foundation
import Testing

@Suite("DailyNutrition Missing vs Measured Zero & Provenance")
struct DailyNutritionTests {
    @Test("AC-DOM-5C: DailyNutrition encodes mixed per-nutrient provenance and nil missing nutrients")
    func dailyNutritionMixedProvenanceRoundTrip() throws {
        let mixed = DailyNutrition(
            measuredCaloriesKcal: 600,
            measuredProteinGrams: 145,
            measuredCarbsGrams: nil,
            measuredFatGrams: nil,
            targetCaloriesKcal: 2400,
            targetProteinGrams: 160,
            source: .appleHealth,
            caloriesSource: .appleHealth,
            proteinSource: .fitatuViaHealthKit
        )
        #expect(mixed.measuredCaloriesKcal == 600)
        #expect(mixed.measuredProteinGrams == 145)
        #expect(mixed.measuredCarbsGrams == nil)
        #expect(mixed.measuredFatGrams == nil)
        #expect(mixed.caloriesSource == .appleHealth)
        #expect(mixed.proteinSource == .fitatuViaHealthKit)
        #expect(mixed.hasFitatuNutrients)
        #expect(mixed.isMixedSource)

        let roundTripped = try JSONDecoder().decode(
            DailyNutrition.self,
            from: JSONEncoder().encode(mixed)
        )
        #expect(roundTripped == mixed)
        #expect(roundTripped.measuredCarbsGrams == nil)
        #expect(roundTripped.measuredFatGrams == nil)
    }

    @Test("AC-DOM-5D: DailyNutrition preserves genuine measured zero and decodes legacy JSON")
    func dailyNutritionMeasuredZeroAndLegacyDecode() throws {
        let measuredZero = DailyNutrition(
            measuredCaloriesKcal: 0,
            measuredProteinGrams: 0,
            measuredCarbsGrams: nil,
            measuredFatGrams: nil,
            targetCaloriesKcal: 2400,
            targetProteinGrams: 160,
            source: .fitatuViaHealthKit
        )
        let decodedZero = try JSONDecoder().decode(
            DailyNutrition.self,
            from: JSONEncoder().encode(measuredZero)
        )
        #expect(decodedZero.measuredCaloriesKcal == 0)
        #expect(decodedZero.measuredProteinGrams == 0)
        #expect(decodedZero.measuredCarbsGrams == nil)
        #expect(decodedZero.caloriesSource == .fitatuViaHealthKit)
        #expect(!decodedZero.isMixedSource)
        #expect(decodedZero.hasFitatuNutrients)

        let legacyNutritionJSON = Data(
            """
            {"caloriesKcal":2000,"proteinGrams":150,"carbsGrams":220,"fatGrams":65,\
            "targetCaloriesKcal":2400,"targetProteinGrams":160,"source":"fitatuViaHealthKit"}
            """.utf8
        )
        let legacyDecoded = try JSONDecoder().decode(DailyNutrition.self, from: legacyNutritionJSON)
        #expect(legacyDecoded.measuredCaloriesKcal == 2000)
        #expect(legacyDecoded.caloriesSource == .fitatuViaHealthKit)
        #expect(legacyDecoded.fatSource == .fitatuViaHealthKit)
    }
}
