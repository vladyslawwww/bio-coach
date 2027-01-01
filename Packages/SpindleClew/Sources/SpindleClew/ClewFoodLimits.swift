import SpindleDomain

/// What no food can be. Each doubt is worded for Clew to act on, after the food's name.
struct ClewFoodLimits {
    /// Pure fat, the most energy 100 g of food can hold, with room for rounding on packs.
    private static let mostEnergy = 910.0
    /// Protein, carbohydrates and fat cannot weigh more than the food, except by rounding.
    private static let mostMacros = 105.0
    /// A serving has no fixed weight, so these only catch a slip in units or digits.
    private static let mostServingEnergy = 5000.0
    private static let heaviestServing = 2000.0

    let facts: FoodFacts
    let unit: FoodUnit

    func doubt(isEstimate: Bool, alcoholGrams: Double) -> String? {
        wholeDoubt ?? nutrientDoubt ?? (isEstimate ? energyDoubt(alcoholGrams: alcoholGrams) : nil)
    }

    private var wholeDoubt: String? {
        let macros = facts.proteinGrams + facts.carbsGrams + facts.fatGrams
        if unit == .servings {
            let isPossible = facts.energyKcal <= Self.mostServingEnergy && macros <= Self.heaviestServing
            return isPossible ? nil : "has more than one serving can hold. Give numbers for one serving."
        }
        let isPossible = facts.energyKcal <= Self.mostEnergy && macros <= Self.mostMacros
        return isPossible ? nil
            : "has more than 100 \(unit.clewName) of food can hold. Give numbers for 100."
    }

    /// A part cannot weigh more than the whole, except by rounding.
    private var nutrientDoubt: String? {
        facts.nutrients.first { nutrient, amount in
            amount / nutrient.unit.perGram > most(of: nutrient) * 1.05 + 0.5
        }.map { nutrient, _ in
            "has more \(nutrient.rawValue) than it can hold. It is in \(nutrient.unit.rawValue)."
        }
    }

    private func most(of nutrient: Nutrient) -> Double {
        switch nutrient {
        case .sugars: facts.carbsGrams
        case .saturates, .monounsaturates, .polyunsaturates, .omega3, .omega6: facts.fatGrams
        default: unit == .servings ? Self.heaviestServing : 100
        }
    }

    /// An estimate's energy has to follow from what is in it. Packs round and may leave out alcohol.
    private func energyDoubt(alcoholGrams: Double) -> String? {
        let parts = 4 * facts.proteinGrams + 4 * facts.carbsGrams + 9 * facts.fatGrams
            + 2 * (facts.nutrients[.fiber] ?? 0) + 7 * max(0, alcoholGrams)
        guard abs(parts - facts.energyKcal) > max(25, 0.2 * max(parts, facts.energyKcal)) else { return nil }
        return "has \(Int(facts.energyKcal)) kcal, but its protein, carbs and fat give \(Int(parts)) kcal. "
            + "Correct them, or add alcohol_g if it has alcohol."
    }
}
