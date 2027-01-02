import Foundation
import SpindleDomain

/// One item as Fitatu printed it, with facts for the unit's basis.
struct FitatuItem {
    let name: String
    let unit: FoodUnit
    let amount: Double
    let facts: FoodFacts
    let portion: FoodPortion?

    func food(id: UUID) throws -> Food {
        try Food(
            id: id,
            name: name,
            unit: unit,
            facts: facts,
            portions: [portion].compactMap(\.self),
            origin: .fitatuImport
        )
    }
}

struct FitatuRowReader {
    enum Column: String {
        case date = "Data"
        case meal = "Posiłek"
        case item = "Produkty i potrawy"
        case portion = "Miara użyteczna"
        case weight = "ilość (g)"
        case energy = "kalorie (kcal)"
        case protein = "Białka (g)"
        case carbs = "Węglowodany (g)"
        case fat = "Tłuszcze (g)"
        case sodium = "Sód (mg)"
    }

    static let itemColumn = Column.item.rawValue

    private static let nutrientColumns: [String: Nutrient] = [
        "Nasycone (g)": .saturates, "Jednonienasycone (g)": .monounsaturates,
        "Wielonienasycone (g)": .polyunsaturates, "Kwas omega 3 (g)": .omega3, "Kwas omega 6 (g)": .omega6,
        "Cukry (g)": .sugars, "Cholesterol (mg)": .cholesterol, "Błonnik (g)": .fiber,
        "Kofeina (mg)": .caffeine, "Kwas foliowy (ug)": .folate, "Witamina A (ug)": .vitaminA,
        "Witamina B1 (mg)": .vitaminB1, "Witamina B2 (mg)": .vitaminB2, "Witamina B5 (mg)": .vitaminB5,
        "Witamina B6 (mg)": .vitaminB6, "Biotyna (ug)": .biotin, "Witamina B12 (ug)": .vitaminB12,
        "Witamina C (mg)": .vitaminC, "Witamina D (ug)": .vitaminD, "Witamina E (mg)": .vitaminE,
        "Witamina PP (mg)": .vitaminB3, "Witamina K (ug)": .vitaminK, "Cynk (mg)": .zinc,
        "Fosfor (mg)": .phosphorus, "Jod (ug)": .iodine, "Magnez (mg)": .magnesium, "Miedź (mg)": .copper,
        "Potas (mg)": .potassium, "Selen (ug)": .selenium, "Wapń (mg)": .calcium, "Żelazo (mg)": .iron,
        "Sól (g)": .salt,
    ]

    private let columns: [String: Int]

    init?(header: [Int: String]) {
        columns = Dictionary(header.map { ($1, $0) }, uniquingKeysWith: min)
        let needed: [Column] = [.date, .meal, .portion, .weight, .energy, .protein, .carbs, .fat]
        guard needed.allSatisfy({ columns[$0.rawValue] != nil }) else { return nil }
    }

    func text(_ column: Column, in row: [Int: String]) -> String {
        text(column.rawValue, in: row)
    }

    private func text(_ header: String, in row: [Int: String]) -> String {
        columns[header].flatMap { row[$0] }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func number(_ header: String, in row: [Int: String]) -> Double? {
        Double(text(header, in: row).replacingOccurrences(of: ",", with: "."))
            .flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
    }

    /// `nil` when the amount or a main number is missing. Throws when the numbers cannot be true.
    func item(in row: [Int: String]) throws -> FitatuItem? {
        // Portions look like "63x g" or "1x opakowanie".
        let parts = text(.portion, in: row).split(separator: "x", maxSplits: 1).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        guard
            parts.count == 2, let count = Double(parts[0].replacingOccurrences(of: ",", with: ".")),
            count.isFinite, count > 0,
            let energy = number(Column.energy.rawValue, in: row),
            let protein = number(Column.protein.rawValue, in: row),
            let carbs = number(Column.carbs.rawValue, in: row),
            let fat = number(Column.fat.rawValue, in: row)
        else { return nil }
        let weight = number(Column.weight.rawValue, in: row).flatMap { $0 > 0 ? $0 : nil }
        let isMeasured = parts[1] == "g" || parts[1] == "ml"
        let portion = try isMeasured ? nil : weight
            .map { try FoodPortion(name: parts[1], amount: $0 / count) }
        let unit: FoodUnit = parts[1] == "ml" ? .milliliters
            : isMeasured || weight != nil ? .grams : .servings
        let amount = isMeasured ? count : weight ?? count
        return try FitatuItem(
            name: text(.item, in: row),
            unit: unit,
            amount: amount,
            facts: FoodFacts(
                energyKcal: energy,
                proteinGrams: protein,
                carbsGrams: carbs,
                fatGrams: fat,
                nutrients: nutrients(in: row)
            )
            .scaled(by: unit.basis / amount),
            portion: portion
        )
    }

    private func nutrients(in row: [Int: String]) -> [Nutrient: Double] {
        var values = Self.nutrientColumns.reduce(into: [Nutrient: Double]()) { result, column in
            result[column.value] = number(column.key, in: row)
        }
        // EU labels define salt as 2.5 times sodium.
        values[.salt] = values[.salt] ?? number(Column.sodium.rawValue, in: row).map { $0 * 2.5 / 1000 }
        return values
    }
}
