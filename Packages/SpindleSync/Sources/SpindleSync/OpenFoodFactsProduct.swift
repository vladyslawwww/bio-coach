import Foundation
import SpindleDomain

struct OpenFoodFactsReply: Decodable {
    let product: OpenFoodFactsProduct?
}

/// The parts of a product page Spindle uses. Volunteers fill these in, so any field can be missing or wrong.
struct OpenFoodFactsProduct: Decodable {
    /// Numbers arrive as numbers or as text.
    private struct LooseNumber: Decodable {
        let value: Double?

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            do {
                value = try container.decode(Double.self)
            } catch {
                value = try Double(container.decode(String.self).replacingOccurrences(of: ",", with: "."))
            }
        }
    }

    private struct AnyValue: Decodable {
        let number: Double?

        init(from decoder: any Decoder) {
            do {
                number = try LooseNumber(from: decoder).value
            } catch {
                number = nil
            }
        }
    }

    private enum CodingKeys: String, CodingKey {
        case polishName = "product_name_pl"
        case name = "product_name"
        case brands, nutriments
        case packAmount = "product_quantity"
        case packUnit = "product_quantity_unit"
        case servingAmount = "serving_quantity"
        case servingUnit = "serving_quantity_unit"
    }

    private static let nutrientKeys: [Nutrient: String] = [
        .sugars: "sugars", .saturates: "saturated-fat", .monounsaturates: "monounsaturated-fat",
        .polyunsaturates: "polyunsaturated-fat", .omega3: "omega-3-fat", .omega6: "omega-6-fat",
        .fiber: "fiber", .salt: "salt", .cholesterol: "cholesterol", .caffeine: "caffeine",
        .vitaminA: "vitamin-a", .vitaminB1: "vitamin-b1", .vitaminB2: "vitamin-b2", .vitaminB3: "vitamin-pp",
        .vitaminB5: "pantothenic-acid", .vitaminB6: "vitamin-b6", .biotin: "biotin", .folate: "vitamin-b9",
        .vitaminB12: "vitamin-b12", .vitaminC: "vitamin-c", .vitaminD: "vitamin-d", .vitaminE: "vitamin-e",
        .vitaminK: "vitamin-k", .calcium: "calcium", .copper: "copper", .iodine: "iodine", .iron: "iron",
        .magnesium: "magnesium", .phosphorus: "phosphorus", .potassium: "potassium", .selenium: "selenium",
        .zinc: "zinc",
    ]

    private let polishName: String?
    private let name: String?
    private let brands: String?
    private let packAmount: AnyValue?
    private let packUnit: String?
    private let servingAmount: AnyValue?
    private let servingUnit: String?
    private let nutriments: [String: AnyValue]?

    func lookup(barcode: String) -> FoodLookup {
        let title = [polishName, name].compactMap(\.self)
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let brand = brands?.split(separator: ",").first.map(String.init)
        do {
            guard let facts = try facts(), let label = title ?? brand else { return .incomplete(name: title) }
            return try .found(Food(
                name: label,
                brand: brand,
                barcodes: [barcode],
                unit: unit == "ml" ? .milliliters : .grams,
                facts: facts,
                portions: portions(),
                origin: .openFoodFacts
            ))
        } catch {
            return .incomplete(name: title)
        }
    }

    /// What the amounts are in: `g`, `ml`, or something Spindle does not convert.
    private var unit: String {
        [packUnit, servingUnit].compactMap { $0?.lowercased() }.first { !$0.isEmpty } ?? "g"
    }

    private func per100(_ key: String) -> Double? {
        nutriments?["\(key)_100g"]?.number
    }

    /// `nil` when the essentials are missing or cannot be true for 100 g.
    private func facts() throws -> FoodFacts? {
        let energy = per100("energy-kcal") ?? per100("energy-kj").map { $0 / 4.184 }
        guard
            let energy, let protein = per100("proteins"), let carbs = per100("carbohydrates"),
            let fat = per100("fat"), energy <= 910, protein + carbs + fat <= 105
        else { return nil }
        // Every weight arrives in grams, whatever the label printed.
        let nutrients = Self.nutrientKeys.reduce(into: [Nutrient: Double]()) { result, item in
            guard let grams = per100(item.value), (0 ... 100).contains(grams) else { return }
            result[item.key] = grams * item.key.unit.perGram
        }
        return try FoodFacts(
            energyKcal: energy,
            proteinGrams: protein,
            carbsGrams: carbs,
            fatGrams: fat,
            nutrients: nutrients
        )
    }

    private func portions() throws -> [FoodPortion] {
        guard ["g", "ml"].contains(unit) else { return [] }
        let pack = packAmount?.number.flatMap { $0 > 0 ? $0 : nil }
        let serving = servingAmount?.number.flatMap { $0 > 0 ? $0 : nil }
        return try [
            pack.map { try FoodPortion(name: "Pack", amount: $0) },
            serving != pack && (servingUnit?.lowercased() ?? unit) == unit
                ? serving.map { try FoodPortion(name: "Serving", amount: $0) }
                : nil,
        ].compactMap(\.self)
    }
}
