import Foundation
import SpindleDomain

/// A food that Spindle does not have yet, with numbers from a pack or Clew's own estimate.
struct ClewFoodFacts {
    /// Pure fat, the most energy 100 g of food can hold, with room for rounding on packs.
    private static let mostEnergy = 910.0
    /// Protein, carbohydrates and fat cannot weigh more than the food, except by rounding.
    private static let mostMacros = 105.0
    /// A serving has no fixed weight, so these only catch a slip in units or digits.
    private static let mostServingEnergy = 5000.0
    private static let heaviestServing = 2000.0
    private static let smallestEstimateMargin = 0.05
    private static let longestName = 120

    private let fields: [String: BYOKJSONValue]
    private let name: String

    init(_ fields: [String: BYOKJSONValue]) {
        self.fields = fields
        name = fields["name"]?.stringValue ?? ""
    }

    func food() throws -> Food {
        guard let unit = FoodUnit(clewName: fields["unit"]?.stringValue ?? "g") else {
            throw problem("needs a unit of g, ml or serving.")
        }
        guard name.count <= Self.longestName else {
            throw ClewFood.Problem(message: "Keep a food's name under \(Self.longestName) characters.")
        }
        let isPack = fields["source"]?.stringValue == "pack"
        guard isPack || fields["source"]?.stringValue == "estimate" else {
            throw problem("needs source: pack for printed numbers, estimate for your own.")
        }
        let facts = try facts()
        try check(facts, unit: unit, isPack: isPack)
        do {
            return try Food(
                name: name,
                brand: fields["brand"]?.stringValue,
                barcodes: isPack ? barcodes() : [],
                unit: unit,
                facts: facts,
                origin: isPack ? .label : .estimate,
                estimateMargin: isPack ? nil : estimateMargin()
            )
        } catch is DomainValidationError {
            throw problem("needs a name and possible numbers.")
        }
    }

    private func facts() throws -> FoodFacts {
        func number(_ field: String) throws -> Double {
            guard let value = fields[field]?.doubleValue else {
                throw problem("needs \(field) for 100 g, 100 ml or one serving.")
            }
            return value
        }
        do {
            return try FoodFacts(
                energyKcal: number("energy_kcal"),
                proteinGrams: number("protein_g"),
                carbsGrams: number("carbs_g"),
                fatGrams: number("fat_g"),
                nutrients: nutrients()
            )
        } catch is DomainValidationError {
            throw problem("has a negative or impossible number.")
        }
    }

    private func nutrients() throws -> [Nutrient: Double] {
        try (fields["nutrients"]?.arrayValue ?? []).reduce(into: [:]) { known, item in
            let name = item.objectValue?["name"]?.stringValue ?? ""
            guard let nutrient = Nutrient(rawValue: name) else {
                throw problem("has an unknown nutrient, \(name).")
            }
            guard let amount = item.objectValue?["amount"]?.doubleValue else {
                throw problem("needs an amount for \(name). Leave out nutrients you do not know.")
            }
            known[nutrient] = amount
        }
    }

    private func check(_ facts: FoodFacts, unit: FoodUnit, isPack: Bool) throws {
        let isServing = unit == .servings
        let macros = facts.proteinGrams + facts.carbsGrams + facts.fatGrams
        guard
            facts.energyKcal <= (isServing ? Self.mostServingEnergy : Self.mostEnergy),
            macros <= (isServing ? Self.heaviestServing : Self.mostMacros)
        else {
            throw problem(isServing
                ? "has more than one serving can hold. Give numbers for one serving."
                : "has more than 100 \(unit.clewName) of food can hold. Give numbers for 100.")
        }
        try checkNutrients(facts, heaviest: isServing ? Self.heaviestServing : 100)
        if !isPack {
            try checkEnergy(facts)
        }
    }

    /// A part cannot weigh more than the whole, except by rounding.
    private func checkNutrients(_ facts: FoodFacts, heaviest: Double) throws {
        for (nutrient, amount) in facts.nutrients {
            let whole = switch nutrient {
            case .sugars: facts.carbsGrams
            case .saturates, .monounsaturates, .polyunsaturates, .omega3, .omega6: facts.fatGrams
            default: heaviest
            }
            guard amount / nutrient.unit.perGram <= whole * 1.05 + 0.5 else {
                throw problem(
                    "has more \(nutrient.rawValue) than it can hold. It is in \(nutrient.unit.rawValue)."
                )
            }
        }
    }

    /// An estimate's energy has to follow from what is in it. Packs round and may leave out alcohol.
    private func checkEnergy(_ facts: FoodFacts) throws {
        let alcohol = max(0, fields["alcohol_g"]?.doubleValue ?? 0)
        let parts = 4 * facts.proteinGrams + 4 * facts.carbsGrams + 9 * facts.fatGrams
            + 2 * (facts.nutrients[.fiber] ?? 0) + 7 * alcohol
        guard abs(parts - facts.energyKcal) > max(25, 0.2 * max(parts, facts.energyKcal)) else { return }
        throw problem(
            "has \(Int(facts.energyKcal)) kcal, but its protein, carbs and fat give \(Int(parts)) kcal. "
                + "Correct them, or add alcohol_g if it has alcohol."
        )
    }

    private func estimateMargin() throws -> Double {
        let field = "margin_percent"
        guard
            let margin = try ClewFood.margin(fields[field], of: field),
            margin >= Self.smallestEstimateMargin
        else {
            throw problem("is an estimate, so it needs \(field) of at least 5: how far off it could be.")
        }
        return margin
    }

    private func barcodes() throws -> Set<String> {
        guard let code = fields["barcode"]?.stringValue, !code.isEmpty else { return [] }
        guard (8 ... 14).contains(code.count), code.allSatisfy(\.isNumber) else {
            throw problem("has a barcode that is not 8 to 14 digits.")
        }
        return [code]
    }

    private func problem(_ text: String) -> ClewFood.Problem {
        ClewFood.Problem(message: "\(name.isEmpty ? "A food without a name" : name) \(text)")
    }
}
