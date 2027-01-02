import Foundation
import SpindleDomain
import SpindleVision
import Testing

// WHITEBOX: the draft is app-internal and holds the rules for what gets saved.
@testable import SpindleFoodLogging

@Suite("Food editor draft")
struct FoodEditorDraftTests {
    private static func label(_ rows: [String]) -> NutritionLabel? {
        NutritionLabel(LabelScan(rows: rows.map { LabelScan.Row(text: $0) }))
    }

    private static func estimate() throws -> Food {
        let facts = try FoodFacts(
            energyKcal: 123.456,
            proteinGrams: 6.789,
            carbsGrams: 10,
            fatGrams: 5,
            nutrients: [.salt: 1, .iron: 2]
        )
        return try Food(
            name: "Curry",
            brand: "Próbna",
            barcodes: ["5900000000008"],
            facts: facts,
            portions: [FoodPortion(name: "Pack", amount: 400), FoodPortion(name: "Bowl", amount: 250)],
            origin: .estimate,
            estimateMargin: 0.3
        )
    }

    private static let full = [
        "100 g", "Energia 358 kcal", "Tłuszcz 1,2 g", "Węglowodany 71 g", "Białko 12 g", "Sól 0,5 g",
    ]

    @Test("Renaming a food or changing its pack keeps its exact numbers, origin and margin")
    func renaming() throws {
        let food = try Self.estimate()
        let start = FoodEditorStart(food: food)
        var draft = FoodEditorDraft(start)
        draft.name = "Green curry"
        draft.pack = "500"
        let saved = try draft.food(from: start)
        #expect(saved.id == food.id)
        #expect(saved.name == "Green curry")
        #expect(saved.brand == food.brand)
        #expect(saved.barcodes == food.barcodes)
        #expect(saved.facts == food.facts)
        #expect(saved.origin == .estimate)
        #expect(saved.estimateMargin == 0.3)
        #expect(saved.portions.map(\.amount) == [500, 250])
    }

    @Test("Correcting a number makes it the user's own, and keeps what the editor does not show")
    func correcting() throws {
        let start = try FoodEditorStart(food: Self.estimate())
        var draft = FoodEditorDraft(start)
        draft.protein = "8,5"
        let saved = try draft.food(from: start)
        #expect(saved.facts.proteinGrams == 8.5)
        #expect(saved.facts.nutrients == [.salt: 1, .iron: 2])
        #expect(saved.origin == .manual)
        #expect(saved.estimateMargin == nil)
    }

    @Test("Correcting one number keeps the others exact") func exact() throws {
        let facts = try FoodFacts(
            energyKcal: 123.456,
            proteinGrams: 6.789,
            carbsGrams: 10.004,
            fatGrams: 5.001,
            nutrients: [.salt: 0.004]
        )
        let food = try Food(
            name: "Curry",
            facts: facts,
            portions: [FoodPortion(name: "Pack", amount: 500.125)],
            origin: .manual
        )
        let start = FoodEditorStart(food: food)
        var draft = FoodEditorDraft(start)
        draft.nutrients[.sugars] = "3"
        let saved = try draft.food(from: start)
        #expect(saved.facts.energyKcal == 123.456)
        #expect(saved.facts.proteinGrams == 6.789)
        #expect(saved.facts.carbsGrams == 10.004)
        #expect(saved.facts.fatGrams == 5.001)
        #expect(saved.facts.nutrients == [.salt: 0.004, .sugars: 3])
        #expect(saved.portions.map(\.amount) == [500.125])
    }

    @Test("A pack in grams is not a pack in millilitres, also when a photo says so") func packUnit() throws {
        let start = try FoodEditorStart(food: Self.estimate())
        var draft = FoodEditorDraft(start)
        draft.unit = .grams
        #expect(draft.pack == "400", "The same unit changes nothing")
        _ = draft.fill(
            from: Self.label(["100 ml", "Energia 45 kcal", "Tłuszcz 1 g", "Węglowodany 5 g", "Białko 3 g"]),
            unlessChangedSince: draft
        )
        #expect(draft.unit == .milliliters)
        #expect(try draft.food(from: start).portions.isEmpty)
    }

    @Test("Another unit drops numbers that were stated for the old one")
    func anotherUnit() throws {
        let start = try FoodEditorStart(food: Self.estimate())
        var draft = FoodEditorDraft(start)
        draft.unit = .servings
        let saved = try draft.food(from: start)
        #expect(saved.portions.isEmpty)
        #expect(saved.facts.nutrients == [.salt: 1])
    }

    @Test("Numbers for 100 g cannot add up to more than that, but a serving can") func impossible() throws {
        var draft = FoodEditorDraft(FoodEditorStart(name: "Skyr"))
        draft.energy = "640"
        draft.protein = "95"
        draft.carbs = "11"
        draft.fat = "0"
        #expect(throws: DomainValidationError.invalidFoodFacts) { try draft.food(from: FoodEditorStart()) }
        draft.carbs = "10"
        #expect(try draft.food(from: FoodEditorStart()).facts.proteinGrams == 95)
        draft.carbs = "50"
        draft.unit = .milliliters
        #expect(try draft.food(from: FoodEditorStart()).facts.carbsGrams == 50)
        draft.carbs = "56"
        #expect(throws: DomainValidationError.invalidFoodFacts) { try draft.food(from: FoodEditorStart()) }
        draft.carbs = "110"
        draft.unit = .servings
        #expect(try draft.food(from: FoodEditorStart()).facts.carbsGrams == 110)
    }

    @Test("Says which number cannot be true") func doubts() throws {
        var draft = FoodEditorDraft(FoodEditorStart(name: "Oil"))
        draft.energy = "910"
        draft.fat = "100"
        #expect(draft.doubt(from: FoodEditorStart()) == nil)
        draft.energy = "3700"
        #expect(draft.doubt(from: FoodEditorStart())?.contains("not kJ") == true)
        draft.energy = "900"
        draft.carbs = "6"
        #expect(draft.doubt(from: FoodEditorStart())?.contains("weigh more than 100 g") == true)
        draft.unit = .servings
        #expect(draft.doubt(from: FoodEditorStart()) == nil)
        let heavy = try Food(
            name: "Old import",
            facts: FoodFacts(energyKcal: 950, proteinGrams: 0, carbsGrams: 0, fatGrams: 108),
            origin: .fitatuImport
        )
        let start = FoodEditorStart(food: heavy)
        #expect(FoodEditorDraft(start).doubt(from: start) == nil, "It can still be renamed")
    }

    @Test("Names the first thing still missing") func missing() {
        var draft = FoodEditorDraft(FoodEditorStart(name: " ", barcode: "5900000000008"))
        #expect(draft.firstMissing == .name)
        draft.name = "Skyr"
        #expect(draft.firstMissing == .energy)
        draft.energy = "64"
        draft.protein = "12"
        draft.carbs = "4"
        draft.fat = "much"
        #expect(draft.firstMissing == .fat)
        draft.fat = "0"
        #expect(draft.firstMissing == nil)
    }

    @Test("A photo fills an empty form, and the food keeps its barcode") func photo() throws {
        let start = FoodEditorStart(name: "Chleb", barcode: "5900000000008")
        var draft = FoodEditorDraft(start)
        let message = draft.fill(from: Self.label(Self.full), unlessChangedSince: draft)
        #expect(message == "Filled in. Check the numbers against the pack.")
        let saved = try draft.food(from: start)
        #expect(saved.facts.energyKcal == 358)
        #expect(saved.facts.nutrients == [.salt: 0.5])
        #expect(saved.origin == .label)
        #expect(saved.barcodes == ["5900000000008"])
    }

    @Test("A number the photo does not show is emptied, so none is left from an older reading")
    func partialPhoto() throws {
        var draft = try FoodEditorDraft(FoodEditorStart(food: Self.estimate()))
        let message = draft.fill(
            from: Self.label(["100 g", "Energia 358 kcal", "Białko 12 g"]), unlessChangedSince: draft
        )
        #expect(message == "Filled in what was clear. Type in the empty numbers.")
        #expect(draft.energy == "358")
        #expect(draft.protein == "12")
        #expect(draft.carbs.isEmpty)
        #expect(draft.fat.isEmpty)
        #expect(draft.nutrients[.salt] == nil)
        #expect(draft.firstMissing == .carbs)
    }

    @Test("Numbers typed while the photo was read are kept") func typedMeanwhile() {
        let before = FoodEditorDraft()
        var draft = before
        draft.energy = "360"
        draft.nutrients[.salt] = "0,6"
        _ = draft.fill(from: Self.label(Self.full), unlessChangedSince: before)
        #expect(draft.energy == "360")
        #expect(draft.nutrients[.salt] == "0,6")
        #expect(draft.protein == "12")
    }

    @Test("A photo for 100 g fills nothing in when the unit was changed to something else meanwhile")
    func unitChangedMeanwhile() {
        let before = FoodEditorDraft()
        var draft = before
        draft.unit = .servings
        let changed = draft
        #expect(draft.fill(from: Self.label(Self.full), unlessChangedSince: before).contains("100 g"))
        #expect(draft == changed)
        var agreeing = before
        agreeing.unit = .milliliters
        let drink = Self.label(["100 ml", "Energia 45 kcal"])
        _ = agreeing.fill(from: drink, unlessChangedSince: before)
        #expect(agreeing.energy == "45")
    }

    @Test("A photo without a readable table changes nothing") func unreadablePhoto() {
        var draft = FoodEditorDraft()
        draft.energy = "360"
        let before = draft
        #expect(draft.fill(from: nil, unlessChangedSince: before).contains("try again"))
        #expect(draft == before)
    }
}
