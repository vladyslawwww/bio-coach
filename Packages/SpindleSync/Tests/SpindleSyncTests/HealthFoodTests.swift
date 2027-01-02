import Foundation
import SpindleDomain
import Testing

// WHITEBOX: the HealthKit type and unit of each nutrient are internal
@testable import SpindleSync
#if canImport(HealthKit)
    import HealthKit
#endif

#if canImport(HealthKit)
    @Suite("Food in Apple Health")
    struct HealthFoodTests {
        @Test("Each nutrient goes to its own type in its own unit, and unknown ones are left out")
        func quantities() throws {
            let facts = try FoodFacts(
                energyKcal: 250,
                proteinGrams: 10,
                carbsGrams: 30,
                fatGrams: 9,
                nutrients: [.salt: 2.5, .vitaminD: 5, .iron: 14, .caffeine: 80, .omega3: 1]
            )
            let written = HealthFood.quantities.reduce(into: [HKQuantityType: HKQuantity]()) { found, item in
                found[item.type] = item.amount(facts).map { HKQuantity(unit: item.unit, doubleValue: $0) }
            }
            func grams(_ type: HKQuantityTypeIdentifier) -> Double? {
                written[HKQuantityType(type)]?.doubleValue(for: .gram())
            }
            #expect(written[HKQuantityType(.dietaryEnergyConsumed)]?.doubleValue(for: .kilocalorie()) == 250)
            #expect(grams(.dietaryProtein) == 10)
            #expect(grams(.dietaryCarbohydrates) == 30)
            #expect(grams(.dietaryFatTotal) == 9)
            #expect(grams(.dietarySodium) == 1)
            #expect(abs((grams(.dietaryVitaminD) ?? 0) - 0.000_005) < 1e-12)
            #expect(abs((grams(.dietaryIron) ?? 0) - 0.014) < 1e-12)
            #expect(grams(.dietaryCaffeine) == nil, "Written from the caffeine log")
            #expect(written.count == 7)
        }

        @Test("No type is used twice") func distinctTypes() {
            #expect(Set(HealthFood.quantities.map(\.type)).count == HealthFood.quantities.count)
            #expect(HealthFood.quantities.count == 33)
        }

        @Test("Lists only the nutrients a food record actually states") func recordNutrients() throws {
            let source = AppleHealthKitDataSource(healthStore: nil)
            let start = Date(timeIntervalSince1970: 1_800_000_000)
            let water = HealthWriteRecord(id: UUID(), kind: .water, start: start, value: 250)
            #expect(source.nutrients(in: water).isEmpty)

            let facts = try FoodFacts(
                energyKcal: 250,
                proteinGrams: 10,
                carbsGrams: 30,
                fatGrams: 9,
                nutrients: [.salt: 2.5, .iron: 14, .caffeine: 80]
            )
            let food = try Food(name: "Oats", facts: facts, origin: .manual)
            let entry = try FoodEntry(food: food, amount: 100, loggedAt: start)
            let record = try #require(HealthWriteRecord(entry))
            #expect(source.nutrients(in: record) == [
                "DietaryEnergyConsumed",
                "DietaryProtein",
                "DietaryCarbohydrates",
                "DietaryFatTotal",
                "DietarySodium",
                "DietaryIron",
            ])
        }
    }
#endif
