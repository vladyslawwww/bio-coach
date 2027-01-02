import Foundation
import SpindleDomain
import Testing

// WHITEBOX: the draft is app-internal and decides which dishes can be saved.
@testable import SpindleFoodLogging

@Suite("A dish being cooked")
struct FoodDishDraftTests {
    private func ingredient(
        _ name: String, _ amount: Double, unit: FoodUnit = .grams
    ) throws -> FoodEntry {
        let facts = try FoodFacts(energyKcal: 360, proteinGrams: 12, carbsGrams: 72, fatGrams: 2)
        let food = try Food(name: name, unit: unit, facts: facts, origin: .manual)
        return try FoodEntry(food: food, amount: amount, loggedAt: Date(timeIntervalSince1970: 1_800_000_000))
    }

    private func draft(_ ingredients: [FoodEntry], name: String = "", weight: String) -> FoodDishDraft {
        FoodDishDraft(ingredients: ingredients, name: name, cookedWeight: weight)
    }

    @Test("Without a typed weight or name, a dish weighs what went in and is named after it")
    func defaults() throws {
        let salad = try draft([ingredient("Pasta, dry", 300), ingredient("Oats", 200)], weight: "")
        #expect(salad.dish?.name == "Pasta, Oats")
        #expect(salad.dish?.facts.energyKcal == 360)
        #expect(salad.doubt == nil)
        #expect(try draft([ingredient("Pasta", 500)], name: " Lunch ", weight: "1100").dish?.name == "Lunch")
    }

    @Test("A cooked weight that is ten times off, or lighter than what is in it, is questioned")
    func doubts() throws {
        let pasta = try [ingredient("Pasta", 500)]
        #expect(draft(pasta, weight: "1100").doubt == nil)
        #expect(draft(pasta, weight: "110").doubt == "About 500 g went in. Check the cooked weight.")
        #expect(draft(pasta, weight: "2000").doubt == nil)
        let heavy = draft(pasta, weight: "2001")
        #expect(heavy.doubt?.contains("such as water") == true)
        #expect(heavy.dish == nil, "Later plates would count for too little")
        let light = draft(pasta, weight: "400")
        #expect(light.dish == nil)
        #expect(light.doubt?.contains("weigh more") == true)

        let skyrFacts = try FoodFacts(energyKcal: 63, proteinGrams: 12, carbsGrams: 4, fatGrams: 0)
        let skyr = try Food(name: "Skyr", facts: skyrFacts, origin: .manual)
        let skyrEntry = try FoodEntry(
            food: skyr, amount: 300, loggedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
        let tooDry = draft([skyrEntry], weight: "50")
        #expect(tooDry.doubt == "About 300 g went in. Check the cooked weight.")
        #expect(tooDry.dish == nil)
    }

    @Test("Asks for a name when the ingredients suggest none") func nameless() throws {
        let nameless = try [ingredient(",", 100)]
        #expect(draft(nameless, weight: "").dish == nil)
        #expect(draft(nameless, weight: "").doubt == "Type a name for the dish.")
        #expect(draft(nameless, name: "Soup", weight: "").dish?.name == "Soup")
    }

    @Test("A weight is needed when something was not added in grams") func otherUnits() throws {
        let soup = try [ingredient("Pasta", 100), ingredient("Milk", 200, unit: .milliliters)]
        #expect(draft(soup, weight: "").dish == nil)
        #expect(draft(soup, weight: "").doubt == nil)
        #expect(draft(soup, weight: "much").dish == nil)
        #expect(draft(soup, weight: "500").dish != nil)
        #expect(draft(soup, weight: "500").doubt == nil)
        #expect(draft(soup, weight: "3000").doubt?.hasPrefix("Only about 300 g went in.") == true)
    }

    @Test("Serving ingredients need a cooked weight and are not mistaken for grams")
    func servingsIngredients() throws {
        let sauce = try [ingredient("Sauce", 2, unit: .servings)]
        #expect(draft(sauce, weight: "").dish == nil)
        #expect(draft(sauce, weight: "").doubt == nil)
        #expect(draft(sauce, weight: "200").dish != nil)
        #expect(draft(sauce, weight: "200").doubt == nil)
        let tooLight = draft(sauce, weight: "50")
        #expect(tooLight.dish == nil)
        #expect(tooLight.doubt?.contains("weigh more") == true)

        let mixed = try [ingredient("Sauce", 1, unit: .servings), ingredient("Oil", 50)]
        #expect(draft(mixed, weight: "400").dish != nil)
        #expect(draft(mixed, weight: "400").doubt == nil)

        let brothFacts = try FoodFacts(energyKcal: 2, proteinGrams: 0.2, carbsGrams: 0.2, fatGrams: 0)
        let brothFood = try Food(name: "Broth", facts: brothFacts, origin: .manual)
        let broth = try FoodEntry(
            food: brothFood, amount: 1000, loggedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
        let spiceFacts = try FoodFacts(energyKcal: 0, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)
        let spiceFood = try Food(name: "Spice", unit: .servings, facts: spiceFacts, origin: .manual)
        let spice = try FoodEntry(
            food: spiceFood, amount: 1, loggedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
        let impossibleMixed = draft([broth, spice], weight: "1")
        #expect(impossibleMixed.dish == nil)
        #expect(impossibleMixed.doubt?.contains("Check the cooked weight.") == true)
    }
}
