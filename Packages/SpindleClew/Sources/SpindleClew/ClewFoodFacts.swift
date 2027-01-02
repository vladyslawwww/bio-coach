import Foundation
import SpindleDomain

/// A food that Spindle does not have yet, with numbers from a pack or Clew's own estimate.
struct ClewFoodFacts {
    private static let smallestEstimateMargin = 0.05
    private static let longestName = 120

    private let fields: [String: BYOKJSONValue]
    private let name: String

    init(_ fields: [String: BYOKJSONValue]) {
        self.fields = fields
        name = fields["name"]?.stringValue ?? ""
    }

    /// The numbers of a saved food, with those in `sent` in their place.
    init(changing food: Food, to sent: [String: BYOKJSONValue]) {
        var fields: [String: BYOKJSONValue] = [
            "energy_kcal": .number(food.facts.energyKcal), "protein_g": .number(food.facts.proteinGrams),
            "carbs_g": .number(food.facts.carbsGrams), "fat_g": .number(food.facts.fatGrams),
        ]
        fields.merge(sent) { $1 }
        fields["name"] = .string(String(food.name.prefix(Self.longestName)))
        fields["unit"] = .string(food.unit.clewName)
        // Later amounts replace earlier ones. Anything that is not a list is left for the check to refuse.
        if let list = (sent["nutrients"] ?? .array([])).arrayValue {
            fields["nutrients"] = .array(food.facts.nutrients.map { nutrient, amount in
                .object(["name": .string(nutrient.rawValue), "amount": .number(amount)])
            } + list)
        }
        self.init(fields)
    }

    func food() throws -> Food {
        let unitField = fields["unit"] ?? .null
        guard let unit = FoodUnit(clewName: unitField == .null ? "g" : unitField.stringValue ?? "") else {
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
        let limits = try ClewFoodLimits(facts: facts, unit: unit, alcoholGrams: alcohol())
        if let doubt = limits.doubt(isEstimate: !isPack) {
            throw problem(doubt)
        }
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
        guard let json = fields["nutrients"], json != .null else { return [:] }
        guard let list = json.arrayValue else {
            throw problem("needs nutrients as a list of {name, amount} items.")
        }
        return try list.reduce(into: [:]) { known, item in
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

    private func alcohol() throws -> Double {
        guard let json = fields["alcohol_g"], json != .null else { return 0 }
        guard let grams = json.doubleValue, grams.isFinite, grams >= 0 else {
            throw problem("needs alcohol_g in grams, 0 or more.")
        }
        return grams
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
        guard (8 ... 14).contains(code.count), code.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            throw problem("has a barcode that is not 8 to 14 digits.")
        }
        return [code]
    }

    private func problem(_ text: String) -> ClewFood.Problem {
        ClewFood.Problem(message: "\(name.isEmpty ? "A food without a name" : name) \(text)")
    }
}
