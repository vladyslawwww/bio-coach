import Foundation
public import SpindleDomain

/// Loose foods and common dishes from the ANSES-Ciqual 2025 composition table, for food without a barcode.
/// It is part of the app, so it works offline. `scripts/reference-foods/build.py` makes the file.
public struct ReferenceFoods: Sendable {
    /// Ciqual's licence (CC BY 4.0) asks for this wherever its numbers are shown.
    public static let attribution = "ANSES-Ciqual 2025 food composition table, CC BY 4.0"

    private struct Row: Sendable {
        let food: Food
        let names: FoodSearch.Names
    }

    private let rows: [Row]

    /// Reads the table in the app. Takes a moment, so do it once and off the main thread.
    public init() throws {
        guard let file = Bundle.module.url(forResource: "reference-foods", withExtension: "tsv") else {
            throw CocoaError(.fileNoSuchFile)
        }
        try self.init(table: String(contentsOf: file, encoding: .utf8))
    }

    init(table: String) throws {
        let lines = table.split(separator: "\n")
        guard let header = lines.first?.split(separator: "\t", omittingEmptySubsequences: false).last else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let nutrients = try header.split(separator: " ").dropFirst(4).map { name in
            guard let nutrient = Nutrient(rawValue: String(name)) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return nutrient
        }
        rows = try lines.dropFirst().map { try Self.row($0, nutrients: nutrients) }
    }

    public var foods: [Food] {
        rows.map(\.food)
    }

    public func search(_ text: String, limit: Int = 30) -> [Food] {
        FoodSearch(text)?.matches(in: rows, names: \.names, limit: limit).map(\.food) ?? []
    }

    private static func row(_ line: Substring, nutrients: [Nutrient]) throws -> Row {
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard fields.count == 5 else { throw CocoaError(.fileReadCorruptFile) }
        let numbers = fields[4].split(separator: " ").map { Double($0) }
        guard
            let code = Int(fields[0]), numbers.count == nutrients.count + 4,
            let energy = numbers[0], let protein = numbers[1], let carbs = numbers[2], let fat = numbers[3],
            // The same food keeps its identity in every version of the app.
            let id = UUID(uuidString: String(format: "C1C0A100-0000-4000-8000-%012d", code))
        else { throw CocoaError(.fileReadCorruptFile) }
        let food = try Food(
            id: id,
            name: fields[1],
            facts: FoodFacts(
                energyKcal: energy,
                proteinGrams: protein,
                carbsGrams: carbs,
                fatGrams: fat,
                nutrients: zip(nutrients, numbers.dropFirst(4)).reduce(into: [:]) { $0[$1.0] = $1.1 }
            ),
            portions: fields[3].split(separator: ";").map(portion),
            origin: .referenceTable
        )
        // Only everyday foods have names in other languages.
        let others = fields[2].split(separator: ",").map(String.init)
        return Row(food: food, names: FoodSearch.Names([food.name] + others, isCommon: !others.isEmpty))
    }

    /// Written as "1 large=50".
    private static func portion(_ text: Substring) throws -> FoodPortion {
        let parts = text.split(separator: "=")
        guard parts.count == 2, let weight = Double(parts[1]) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return try FoodPortion(name: String(parts[0]), amount: weight)
    }
}
