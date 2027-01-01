import Foundation
import SpindleDomain

/// A dish being cooked: what went in, and what the user typed about the result.
struct FoodDishDraft {
    let ingredients: [FoodEntry]
    let name: String
    let cookedWeight: String

    /// "Potato, Butter" from the start of each ingredient's name, so that a name is optional.
    var suggestedName: String {
        ingredients.prefix(3)
            .compactMap { $0.foodName.split(separator: ",").first.map(String.init) }
            .joined(separator: ", ")
    }

    /// What went in, for a dish that keeps its weight, such as a salad. Needs everything in grams.
    var rawWeight: Double? {
        ingredients.allSatisfy { $0.unit == .grams } ? ingredients.map(\.amount).reduce(0, +) : nil
    }

    private var weight: Double? {
        cookedWeight.isEmpty ? rawWeight : cookedWeight.foodNumber
    }

    /// A lost or extra digit changes every later plate tenfold.
    static func doubt(cookedWeight: Double, from ingredients: [FoodEntry]) -> String? {
        // A millilitre weighs close enough to a gram to notice a wrong digit.
        let weight = ingredients.map(\.amount).reduce(0, +)
        return (0.3 ... 4).contains(cookedWeight / weight)
            ? nil : "About \(weight.foodAmount) g went in. Check the cooked weight."
    }

    var doubt: String? {
        guard let weight, weight > 0, !ingredients.isEmpty else { return nil }
        if let doubt = Self.doubt(cookedWeight: weight, from: ingredients) {
            return doubt
        }
        return dish == nil ? "The protein, carbs and fat in it weigh more. Check the cooked weight." : nil
    }

    /// Nil until there is a weight that can be true.
    var dish: Food? {
        guard let weight else { return nil }
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            return try Food(
                cooking: typed.isEmpty ? suggestedName : typed,
                from: ingredients,
                cookedWeightGrams: weight
            )
        } catch {
            return nil
        }
    }
}
