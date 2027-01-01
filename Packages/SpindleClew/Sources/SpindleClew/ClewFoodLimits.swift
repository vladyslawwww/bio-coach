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

    /// The strongest foods, such as cod liver oil and acerola, stay far below this many days' worth in 100 g.
    private static let mostDaysOfNutrient = 300.0

    let facts: FoodFacts
    let unit: FoodUnit
    let alcoholGrams: Double

    func doubt(isEstimate: Bool) -> String? {
        wholeDoubt ?? nutrientDoubt ?? (isEstimate ? estimateDoubt : packDoubt)
    }

    private var wholeDoubt: String? {
        let contents = facts.proteinGrams + facts.carbsGrams + facts.fatGrams + alcoholGrams
        if unit == .servings {
            let isPossible = facts.energyKcal <= Self.mostServingEnergy && contents <= Self.heaviestServing
            return isPossible ? nil : "has more than one serving can hold. Give numbers for one serving."
        }
        let isPossible = facts.energyKcal <= Self.mostEnergy && contents <= Self.mostMacros
        return isPossible ? nil
            : "has more than 100 \(unit.clewName) of food can hold. Give numbers for 100."
    }

    /// A part cannot weigh more than the whole, except by rounding.
    private var nutrientDoubt: String? {
        facts.nutrients.first { nutrient, amount in
            amount / nutrient.unit.perGram > most(of: nutrient) * 1.05 + 0.5
                || amount > (nutrient.dailyReference ?? .infinity) * Self.mostDaysOfNutrient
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

    private var contentsKcal: Double {
        facts.contentsKcal + 7 * alcoholGrams
    }

    /// An estimate's energy has to follow from what is in it.
    private var estimateDoubt: String? {
        let allowed = max(25, 0.2 * max(contentsKcal, facts.energyKcal))
        return abs(contentsKcal - facts.energyKcal) > allowed ? energyMismatch : nil
    }

    /// Packs round, and sweeteners count as carbohydrates with little energy. Kilojoules sent as kcal are
    /// four times too many.
    private var packDoubt: String? {
        let least = (4 * facts.proteinGrams + 9 * facts.fatGrams) / 2 - 25
        let isPossible = (least ... max(least, 2 * contentsKcal + 25)).contains(facts.energyKcal)
        return isPossible ? nil : energyMismatch
    }

    private var energyMismatch: String {
        "has \(Int(facts.energyKcal)) kcal, but its protein, carbs and fat give \(Int(contentsKcal)) kcal. "
            + "Correct them, or add alcohol_g if it has alcohol."
    }
}
