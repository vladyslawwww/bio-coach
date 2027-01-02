import Foundation
import SpindleDomain
import SpindleVision

/// The editor's text fields.
struct FoodEditorDraft: Equatable {
    /// What a food cannot be logged without, in the order of the screen.
    enum Needed: String {
        case name = "Name"
        case energy = "Energy (kcal)"
        case protein = "Protein (g)"
        case carbs = "Carbs (g)"
        case fat = "Fat (g)"
    }

    static let optionalNutrients: [Nutrient] = [.saturates, .sugars, .fiber, .salt]
    private static let packName = "Pack"

    var name = ""
    /// A pack of 500 g is not 500 ml.
    var unit = FoodUnit.grams {
        didSet {
            if unit != oldValue {
                pack = ""
            }
        }
    }

    var energy = ""
    var protein = ""
    var carbs = ""
    var fat = ""
    var nutrients: [Nutrient: String] = [:]
    var pack = ""
    private var wasScanned = false

    init() {}

    init(_ start: FoodEditorStart) {
        name = start.name
        guard let food = start.food else { return }
        name = food.name
        unit = food.unit
        energy = food.facts.energyKcal.foodInput
        protein = food.facts.proteinGrams.foodInput
        carbs = food.facts.carbsGrams.foodInput
        fat = food.facts.fatGrams.foodInput
        nutrients = food.facts.nutrients.filter { Self.optionalNutrients.contains($0.key) }
            .mapValues(\.foodInput)
        pack = food.portions.first { $0.name == Self.packName }?.amount.foodInput ?? ""
    }

    var firstMissing: Needed? {
        if name.allSatisfy(\.isWhitespace) {
            return .name
        }
        return [(Needed.energy, energy), (.protein, protein), (.carbs, carbs), (.fat, fat)]
            .first { $0.1.foodNumber == nil }?.0
    }

    /// Says which number cannot be true. A food cannot hold more than its own weight, except by rounding, or
    /// more energy than pure fat. 100 ml of honey weighs 142 g.
    func doubt(from start: FoodEditorStart) -> String? {
        guard unit != .servings, nutrition != Self(start).nutrition || start.food == nil else { return nil }
        let hundred = unit == .grams ? "100 g" : "100 ml"
        if (energy.foodNumber ?? 0) > 910 {
            return "\(hundred) cannot have more than 910 kcal. Check that the number is kcal, not kJ."
        }
        let macros = [protein, carbs, fat].compactMap(\.foodNumber).reduce(0, +)
        return macros > (unit == .grams ? 105 : 150)
            ? "Protein, carbs and fat weigh more than \(hundred) together. Check them against the pack." : nil
    }

    /// The draft without what can change while the nutrition stays true.
    private var nutrition: Self {
        var copy = self
        copy.name = ""
        copy.pack = ""
        return copy
    }

    /// Keeps the brand, barcode, other nutrients and other portions of a food being corrected.
    func food(from start: FoodEditorStart) throws -> Food {
        guard
            let energy = energy.foodNumber, let protein = protein.foodNumber,
            let carbs = carbs.foodNumber, let fat = fat.foodNumber
        else { throw DomainValidationError.invalidFoodFacts }
        let old = start.food
        let before = Self(start)
        // Renaming a food must not turn an estimate into a fact, or round its numbers.
        let kept = nutrition == before.nutrition ? old : nil
        guard doubt(from: start) == nil else { throw DomainValidationError.invalidFoodFacts }
        var facts = old?.unit == unit ? old?.facts.nutrients ?? [:] : [:]
        for nutrient in Self.optionalNutrients {
            facts[nutrient] = Self.number(
                nutrients[nutrient],
                unlessStill: before.nutrients[nutrient],
                exactly: old?.facts.nutrients[nutrient]
            )
        }
        let others = old?.unit == unit ? old?.portions.filter { $0.name != Self.packName } ?? [] : []
        let oldPack = old?.portions.first { $0.name == Self.packName }?.amount
        let packAmount = Self.number(pack, unlessStill: before.pack, exactly: oldPack)
        let packs = try packAmount.map { try [FoodPortion(name: Self.packName, amount: $0)] } ?? []
        return try Food(
            id: old?.id ?? UUID(),
            name: name,
            brand: old?.brand,
            barcodes: old?.barcodes ?? Set([start.barcode].compactMap(\.self)),
            unit: unit,
            facts: kept?.facts ?? FoodFacts(
                energyKcal: self.energy == before.energy ? old?.facts.energyKcal ?? energy : energy,
                proteinGrams: self.protein == before.protein ? old?.facts.proteinGrams ?? protein : protein,
                carbsGrams: self.carbs == before.carbs ? old?.facts.carbsGrams ?? carbs : carbs,
                fatGrams: self.fat == before.fat ? old?.facts.fatGrams ?? fat : fat,
                nutrients: facts
            ),
            portions: unit == .servings ? [] : packs + others,
            origin: kept?.origin ?? (wasScanned ? .label : .manual),
            estimateMargin: kept?.estimateMargin
        )
    }

    /// A field shows two decimals. One that was not touched keeps the whole number behind it.
    private static func number(
        _ text: String?,
        unlessStill shown: String?,
        exactly exact: Double?
    ) -> Double? {
        text == shown ? exact ?? text?.foodNumber : text?.foodNumber
    }

    /// Fills in what the photo showed and says what to do next. What it did not show is emptied, because an
    /// old number may be for a serving. Fields typed in meanwhile are kept.
    mutating func fill(from label: NutritionLabel?, unlessChangedSince before: Self) -> String {
        guard let label else {
            return "No column for 100 g or 100 ml could be read. Fill the photo with the table and try again."
        }
        let scanned = label.basis == .grams ? FoodUnit.grams : .milliliters
        guard unit == before.unit || unit == scanned else {
            let hundred = scanned == .grams ? "100 g" : "100 ml"
            return "The photo has numbers for \(hundred). Choose \(hundred) and scan it again."
        }
        unit = scanned
        let main: [(NutritionLabel.Field, WritableKeyPath<Self, String>)] = [
            (.energyKcal, \.energy), (.protein, \.protein), (.carbs, \.carbs), (.fat, \.fat),
        ]
        for (field, path) in main where self[keyPath: path] == before[keyPath: path] {
            self[keyPath: path] = label.values[field]?.foodInput ?? ""
        }
        let optional: [(NutritionLabel.Field, Nutrient)] = [
            (.saturates, .saturates), (.sugars, .sugars), (.fiber, .fiber), (.salt, .salt),
        ]
        for (field, nutrient) in optional where nutrients[nutrient] == before.nutrients[nutrient] {
            nutrients[nutrient] = label.values[field]?.foodInput
        }
        wasScanned = true
        let missing = main.count { self[keyPath: $0.1].isEmpty }
        return missing == 0 ? "Filled in. Check the numbers against the pack."
            : "Filled in what was clear. Type in the empty numbers."
    }
}
