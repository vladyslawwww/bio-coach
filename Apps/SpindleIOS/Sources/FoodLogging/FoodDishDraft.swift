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

    private var finalName: String {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? suggestedName.trimmingCharacters(in: .whitespacesAndNewlines) : typed
    }

    /// What went in, for a dish that keeps its weight, such as a salad. Needs everything in grams.
    var rawWeight: Double? {
        ingredients.allSatisfy { $0.unit == .grams } ? ingredients.map(\.amount).reduce(0, +) : nil
    }

    private var weight: Double? {
        cookedWeight.isEmpty ? rawWeight : cookedWeight.foodNumber
    }

    /// Dry rice triples. Above this, something such as water was left out, or a digit is wrong.
    private static let mostGain = 4.0
    private static let leastLeft = 0.3

    /// A lost or extra digit changes every later plate tenfold.
    static func doubt(cookedWeight: Double, from ingredients: [FoodEntry]) -> String? {
        let known = knownWeight(of: ingredients)
        guard known.grams > 0 else { return nil }
        if known.allKnown, cookedWeight > mostGain * known.grams {
            return "Only about \(known.grams.foodAmount) g went in. Add what is missing, such as water, or "
                + "check the cooked weight."
        }
        return cookedWeight < leastLeft * known.grams
            ? "About \(known.grams.foodAmount) g went in. Check the cooked weight." : nil
    }

    /// A millilitre weighs close enough to a gram to notice a wrong digit, while a serving has no weight.
    private static func knownWeight(of ingredients: [FoodEntry]) -> (grams: Double, allKnown: Bool) {
        let weighed = ingredients.filter { $0.unit != .servings }
        return (weighed.map(\.amount).reduce(0, +), weighed.count == ingredients.count)
    }

    var doubt: String? {
        guard let weight, weight > 0, !ingredients.isEmpty else { return nil }
        if let doubt = Self.doubt(cookedWeight: weight, from: ingredients) {
            return doubt
        }
        if finalName.isEmpty {
            return "Type a name for the dish."
        }
        return dish == nil ? "The protein, carbs and fat in it weigh more. Check the cooked weight." : nil
    }

    /// Nil until there is a weight that can be true.
    var dish: Food? {
        guard let weight else { return nil }
        let known = Self.knownWeight(of: ingredients)
        if
            known.grams > 0,
            (known.allKnown && weight > Self.mostGain * known.grams)
            || weight < Self.leastLeft * known.grams
        {
            return nil
        }
        do {
            return try Food(
                cooking: finalName,
                from: ingredients,
                cookedWeightGrams: weight
            )
        } catch {
            return nil
        }
    }
}
