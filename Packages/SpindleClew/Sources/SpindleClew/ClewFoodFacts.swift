import Foundation
import SpindleDomain

/// A food that Spindle does not have yet, with numbers from a pack or Clew's own estimate.
struct ClewFoodFacts {
    /// Pure fat, the most energy 100 g of food can hold, with room for rounding on packs.
    private static let mostEnergy = 910.0
    /// Protein, carbohydrates and fat cannot weigh more than the food, except by rounding.
    private static let mostMacros = 105.0
    private static let smallestEstimateMargin = 0.05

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
            known[nutrient] = item.objectValue?["amount"]?.doubleValue
        }
    }

    private func check(_ facts: FoodFacts, unit: FoodUnit, isPack: Bool) throws {
        let macros = facts.proteinGrams + facts.carbsGrams + facts.fatGrams
        if unit != .servings, facts.energyKcal > Self.mostEnergy || macros > Self.mostMacros {
            throw problem("has more than 100 \(unit.clewName) of food can hold. Give numbers for 100.")
        }
        let fromMacros = 4 * facts.proteinGrams + 4 * facts.carbsGrams + 9 * facts.fatGrams
        // More energy than the macros explain can be alcohol. Less cannot be right in an estimate.
        if !isPack, facts.hasConsistentEnergy == false, fromMacros > facts.energyKcal {
            throw problem("has energy below what its protein, carbs and fat give (\(Int(fromMacros)) kcal).")
        }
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
