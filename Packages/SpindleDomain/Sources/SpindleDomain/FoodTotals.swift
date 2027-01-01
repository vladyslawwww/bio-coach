/// A nutrient sum with the number of entries that stated it, such as "salt known for 5 of 9 foods".
public struct FoodNutrientTotal: Codable, Equatable, Sendable {
    public let amount: Double
    public let knownEntries: Int
}

/// What a set of food entries adds up to.
public struct FoodTotals: Codable, Equatable, Sendable {
    public let entryCount: Int
    public let energyKcal: Double
    public let proteinGrams: Double
    public let carbsGrams: Double
    public let fatGrams: Double
    /// How far off the energy could be, counting only estimated entries.
    public let energyMarginKcal: Double
    /// Leaves out nutrients no entry states.
    public let nutrients: [Nutrient: FoodNutrientTotal]

    public init(_ entries: [FoodEntry]) {
        func sum(_ value: (FoodEntry) -> Double) -> Double {
            entries.reduce(0) { $0 + value($1) }
        }
        entryCount = entries.count
        energyKcal = sum(\.facts.energyKcal)
        proteinGrams = sum(\.facts.proteinGrams)
        carbsGrams = sum(\.facts.carbsGrams)
        fatGrams = sum(\.facts.fatGrams)
        energyMarginKcal = sum { $0.facts.energyKcal * ($0.estimateMargin ?? 0) }
        nutrients = entries.reduce(into: [:]) { totals, entry in
            for (nutrient, amount) in entry.facts.nutrients {
                let prior = totals[nutrient]
                totals[nutrient] = FoodNutrientTotal(
                    amount: (prior?.amount ?? 0) + amount,
                    knownEntries: (prior?.knownEntries ?? 0) + 1
                )
            }
        }
    }
}
