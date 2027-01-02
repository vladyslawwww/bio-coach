import Foundation
import SpindleDomain
import Testing

private let noon = Date(timeIntervalSince1970: 1_800_000_000)

private func food(_ name: String = "Yoghurt", salt: Double? = 0.1, unit: FoodUnit = .grams) throws -> Food {
    try Food(
        name: name,
        unit: unit,
        facts: FoodFacts(
            energyKcal: 80,
            proteinGrams: 10,
            carbsGrams: 6,
            fatGrams: 2,
            nutrients: salt.map { [.sugars: 4, .salt: $0] } ?? [.sugars: 4]
        ),
        origin: .label
    )
}

@Test("An entry scales facts per 100 to the amount eaten and keeps unknowns unknown")
func entryScalesFacts() throws {
    let entry = try FoodEntry(food: food(unit: .milliliters), amount: 250, loggedAt: noon)
    #expect(entry.facts.energyKcal == 200)
    #expect(entry.facts.proteinGrams == 25)
    #expect(entry.facts.nutrients[.sugars] == 10)
    #expect(entry.facts.nutrients[.fiber] == nil)
    #expect(entry.unit == .milliliters)
    #expect(entry.foodName == "Yoghurt")
}

@Test("AC-2 totals count how many entries stated a nutrient")
func totalsReportCoverage() throws {
    let totals = try FoodTotals([
        FoodEntry(food: food(salt: 0.5), amount: 200, loggedAt: noon),
        FoodEntry(food: food(salt: nil), amount: 100, loggedAt: noon),
        FoodEntry(food: food(salt: 0), amount: 100, loggedAt: noon),
    ])
    #expect(totals.entryCount == 3)
    #expect(totals.energyKcal == 320)
    #expect(totals.proteinGrams == 40)
    #expect(totals.carbsGrams == 24)
    #expect(totals.fatGrams == 8)
    #expect(totals.nutrients[.salt]?.amount == 1)
    #expect(totals.nutrients[.salt]?.knownEntries == 2)
    #expect(totals.nutrients[.sugars]?.knownEntries == 3)
    #expect(totals.nutrients[.fiber] == nil)
    #expect(totals.energyMarginKcal == 0)
}

@Test("A cooked dish spreads its ingredients over the cooked weight")
func cookedDish() throws {
    let ingredients = try [
        FoodEntry(food: food("Meat"), amount: 500, loggedAt: noon),
        FoodEntry(food: food("Flour", salt: nil), amount: 100, loggedAt: noon),
    ]
    let dish = try Food(cooking: "Cutlets", from: ingredients, cookedWeightGrams: 400)
    #expect(dish.facts.energyKcal == 120)
    #expect(dish.facts.proteinGrams == 15)
    #expect(dish.facts.carbsGrams == 9)
    #expect(dish.facts.fatGrams == 3)
    #expect(dish.facts.nutrients[.sugars] == 6)
    #expect(dish.facts.nutrients[.salt] == nil, "One unknown ingredient makes the dish unknown")
    #expect(dish.origin == .cooked)
    let whole = try FoodEntry(food: dish, amount: 400, loggedAt: noon)
    #expect(whole.facts.energyKcal == 480)
}

@Test("Cooking needs ingredients and a real weight", arguments: [0, -1, .nan, .infinity])
func cookedDishRejectsWeight(weight: Double) throws {
    let ingredient = try FoodEntry(food: food(), amount: 100, loggedAt: noon)
    #expect(throws: DomainValidationError.invalidFoodAmount) {
        try Food(cooking: "Soup", from: [ingredient], cookedWeightGrams: weight)
    }
    #expect(throws: DomainValidationError.invalidFoodAmount) {
        try Food(cooking: "Soup", from: [], cookedWeightGrams: 100)
    }
}

@Test("A dish cannot weigh less than the protein, carbs and fat that went in")
func cookedDishKeepsItsSolids() throws {
    let facts = try FoodFacts(energyKcal: 360, proteinGrams: 20, carbsGrams: 60, fatGrams: 4)
    let flour = try FoodEntry(
        food: Food(name: "Flour", facts: facts, origin: .manual), amount: 250, loggedAt: noon
    )
    #expect(throws: DomainValidationError.invalidFoodAmount) {
        try Food(cooking: "Bread", from: [flour], cookedWeightGrams: 199)
    }
    #expect(try Food(cooking: "Bread", from: [flour], cookedWeightGrams: 200).facts.carbsGrams == 75)
}

@Test("Amounts must be positive and finite", arguments: [0, -5, .nan, .infinity])
func rejectsAmounts(amount: Double) throws {
    let item = try food()
    #expect(throws: DomainValidationError.invalidFoodAmount) {
        try FoodEntry(food: item, amount: amount, loggedAt: noon)
    }
    #expect(throws: DomainValidationError.invalidFoodAmount) { try FoodPortion(name: "Cup", amount: amount) }
}

@Test("Facts reject impossible values, including nutrients", arguments: [-0.1, .nan, .infinity, 1_000_001])
func rejectsFacts(value: Double) {
    #expect(throws: DomainValidationError.invalidFoodFacts) {
        try FoodFacts(energyKcal: value, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)
    }
    #expect(throws: DomainValidationError.invalidFoodFacts) {
        try FoodFacts(energyKcal: 1, proteinGrams: 0, carbsGrams: 0, fatGrams: 0, nutrients: [.salt: value])
    }
}

@Test("Names are trimmed and cannot be blank")
func names() throws {
    let item = try Food(name: " Milk ", brand: "  ", facts: food().facts, origin: .manual)
    #expect(item.name == "Milk")
    #expect(item.brand == nil)
    #expect(throws: DomainValidationError.emptyFoodName) { try food(" \n") }
    #expect(throws: DomainValidationError.emptyFoodName) { try FoodPortion(name: " ", amount: 1) }
}

@Test("Only estimates add a margin to the day")
func estimateMargin() throws {
    let totals = try FoodTotals([
        FoodEntry(food: food(), amount: 100, loggedAt: noon, estimateMargin: 0.25),
        FoodEntry(food: food(), amount: 500, loggedAt: noon),
    ])
    #expect(totals.energyKcal == 480)
    #expect(totals.energyMarginKcal == 20)
}

@Test("A margin is a share between none and all", arguments: [-0.1, 1.1, .nan])
func rejectsMargin(margin: Double) throws {
    let item = try food()
    #expect(throws: DomainValidationError.invalidFoodAmount) {
        try FoodEntry(food: item, amount: 1, loggedAt: noon, estimateMargin: margin)
    }
}

@Test("Nutrients are stored by name so the file stays readable")
func nutrientEncoding() throws {
    let facts = try food().facts
    let data = try JSONEncoder().encode(facts)
    #expect(String(bytes: data, encoding: .utf8)?.contains("\"sugars\":4") == true)
    #expect(try JSONDecoder().decode(FoodFacts.self, from: data) == facts)
    #expect(Nutrient.iron.unit.perGram == 1000)
    #expect(Nutrient.vitaminD.unit.perGram == 1_000_000)
    #expect(Nutrient.salt.unit.perGram == 1)
}

@Test("A serving's facts are for one serving, not a hundred")
func servings() throws {
    let plate = try FoodEntry(food: food("Pierogi", unit: .servings), amount: 1.5, loggedAt: noon)
    #expect(plate.facts.energyKcal == 120)
    #expect(plate.source == .manualEntry)
}

@Test("Energy that does not fit the macros is noticed", arguments: [
    (82.0, true), (105.0, true), (57.0, true), (110.0, false), (50.0, false), (343.0, false),
])
func energyCheck(energy: Double, isConsistent: Bool) throws {
    let facts = try FoodFacts(
        energyKcal: energy, proteinGrams: 10, carbsGrams: 6, fatGrams: 2, nutrients: [.fiber: 0]
    )
    #expect(facts.hasConsistentEnergy == isConsistent)
}

@Test("AC-2 unknown fibre is not read as no fibre")
func fibreEnergy() throws {
    func check(energy: Double, _ nutrients: [Nutrient: Double]) throws -> Bool? {
        try FoodFacts(
            energyKcal: energy, proteinGrams: 10, carbsGrams: 10, fatGrams: 4, nutrients: nutrients
        ).hasConsistentEnergy
    }
    #expect(try check(energy: 200, [.fiber: 40]) == true)
    #expect(try check(energy: 200, [.fiber: 0]) == false)
    #expect(try check(energy: 200, [:]) == nil)
    #expect(try check(energy: 20, [:]) == false, "More fibre cannot explain too little energy")
    #expect(try check(energy: 116, [:]) == true)
}

@Test("An estimated ingredient keeps its margin through cooking and portioning")
func cookedMargin() throws {
    let guessed = try FoodEntry(food: food("Meat"), amount: 250, loggedAt: noon, estimateMargin: 0.25)
    let weighed = try FoodEntry(food: food("Rice"), amount: 250, loggedAt: noon)
    let dish = try Food(cooking: "Plov", from: [guessed, weighed], cookedWeightGrams: 800)
    #expect(dish.estimateMargin == 0.125)
    let whole = try FoodTotals([FoodEntry(food: dish, amount: 800, loggedAt: noon)])
    #expect(whole.energyKcal == 400)
    #expect(whole.energyMarginKcal == 50)
    let quarter = try FoodTotals([FoodEntry(food: dish, amount: 200, loggedAt: noon)])
    #expect(quarter.energyMarginKcal == 12.5)
    let plain = try Food(cooking: "Rice", from: [weighed], cookedWeightGrams: 400)
    #expect(plain.estimateMargin == nil)
}

@Test("Guessing the food and the amount adds up, but never past everything")
func combinedMargins() throws {
    let guess = try Food(name: "Soup", facts: food().facts, origin: .estimate, estimateMargin: 0.3)
    func margin(_ amountMargin: Double?) throws -> Double? {
        try FoodEntry(food: guess, amount: 300, loggedAt: noon, estimateMargin: amountMargin).estimateMargin
    }
    #expect(try margin(nil) == 0.3)
    #expect(try margin(0.25) == 0.55)
    #expect(try margin(0.9) == 1)
}

@Test("Stored records that break the rules do not load", arguments: [
    (#""amount":50"#, #""amount":0"#),
    (#""foodName":"Yoghurt""#, #""foodName":" ""#),
    (#""energyKcal":40"#, #""energyKcal":-40"#),
    (#""estimateMargin":0.5"#, #""estimateMargin":2"#),
])
func rejectsInvalidStoredEntry(valid: String, invalid: String) throws {
    let entry = try FoodEntry(food: food(), amount: 50, loggedAt: noon, estimateMargin: 0.5)
    let data = try JSONEncoder().encode(entry)
    #expect(try JSONDecoder().decode(FoodEntry.self, from: data) == entry)
    let text = try #require(String(bytes: data, encoding: .utf8))
    #expect(text.contains(valid))
    let broken = Data(text.replacingOccurrences(of: valid, with: invalid).utf8)
    #expect(throws: DomainValidationError.self) { try JSONDecoder().decode(FoodEntry.self, from: broken) }
}

@Test("A day's nutrition comes from its entries, and no entries is not zero eaten")
func dayFromEntries() throws {
    let target = NutritionDailyTarget(caloriesKcal: 2100, proteinGrams: 140)
    #expect(DailyNutrition(foodLog: [], target: target) == nil)
    let own = try FoodEntry(food: food(), amount: 150, loggedAt: noon)
    let imported = try FoodEntry(food: food(), amount: 100, loggedAt: noon, source: .fitatuImport)
    let day = try #require(DailyNutrition(foodLog: [own, imported], target: target))
    #expect(day.caloriesKcal == 200)
    #expect(day.proteinGrams == 25)
    #expect(day.carbsGrams == 15)
    #expect(day.fatGrams == 5)
    #expect(day.targetCaloriesKcal == 2100)
    #expect(day.source == .manualEntry)
    #expect(DailyNutrition(foodLog: [imported], target: target)?.source == .fitatuImport)
}

@Test("Correcting an entry keeps the numbers it was logged with")
func correctedEntry() throws {
    let entry = try FoodEntry(
        food: food(unit: .milliliters),
        amount: 250,
        loggedAt: noon,
        estimateMargin: 0.2,
        source: .fitatuImport,
        diaryDay: "2026-02-02"
    )
    let later = noon.addingTimeInterval(60)
    let half = try entry.changing(amount: 125, loggedAt: later)
    #expect(half.id == entry.id)
    #expect(half.foodID == entry.foodID)
    #expect(half.facts.energyKcal == 100)
    #expect(half.facts.nutrients == [.sugars: 5, .salt: 0.125])
    #expect(half.loggedAt == later)
    #expect(half.estimateMargin == 0.2)
    #expect(half.source == .fitatuImport)
    #expect(half.unit == .milliliters)
    #expect(half.diaryDay == nil, "No longer a copy of the diary")

    let tinyFacts = try FoodFacts(
        energyKcal: 193.87, proteinGrams: 11, carbsGrams: 8, fatGrams: 6, nutrients: [.salt: 0.03]
    )
    let tiny = try FoodEntry(
        food: Food(name: "Yoghurt", facts: tinyFacts, origin: .manual),
        amount: 0.01,
        loggedAt: noon
    )
    let moved = try tiny.changing(amount: tiny.amount, loggedAt: later)
    #expect(moved.facts == tiny.facts)
    #expect(moved.loggedAt == later)
}

@Test("A cooked dish can be eaten whole")
func wholeDish() throws {
    let dish = try Food(
        cooking: "Soup", from: [FoodEntry(food: food(), amount: 100, loggedAt: noon)], cookedWeightGrams: 250
    )
    #expect(try dish.portions == [FoodPortion(name: "whole dish", amount: 250)])
}

@Test("Reference intakes are stated in the nutrient's own unit")
func referenceIntakes() {
    #expect(Nutrient.vitaminD.dailyReference == 5)
    #expect(Nutrient.iron.dailyReference == 14)
    #expect(Nutrient.cholesterol.dailyReference == nil)
    #expect(Nutrient.allCases.filter(\.isLimited) == [.sugars, .saturates, .salt])
    #expect(Nutrient.allCases.allSatisfy { ($0.dailyReference ?? 1) > 0 })
}
