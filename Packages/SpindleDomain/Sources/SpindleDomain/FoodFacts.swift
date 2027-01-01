/// What a food's facts and amounts are measured in. Never converted into each other.
public enum FoodUnit: String, Codable, Equatable, Sendable {
    case grams
    case milliliters
    /// For food with no known weight, such as one restaurant plate.
    case servings

    /// The amount a food's facts are stated for.
    public var basis: Double {
        self == .servings ? 1 : 100
    }
}

/// Energy and nutrients for a stated amount of food. A nutrient that is absent is unknown, never zero.
public struct FoodFacts: Codable, Equatable, Sendable {
    public let energyKcal: Double
    public let proteinGrams: Double
    public let carbsGrams: Double
    public let fatGrams: Double
    public let nutrients: [Nutrient: Double]

    public init(
        energyKcal: Double,
        proteinGrams: Double,
        carbsGrams: Double,
        fatGrams: Double,
        nutrients: [Nutrient: Double] = [:]
    ) throws {
        let values = [energyKcal, proteinGrams, carbsGrams, fatGrams] + nutrients.values
        guard values.allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw DomainValidationError.invalidFoodFacts
        }
        self.energyKcal = energyKcal
        self.proteinGrams = proteinGrams
        self.carbsGrams = carbsGrams
        self.fatGrams = fatGrams
        self.nutrients = nutrients
    }

    /// Whether the energy fits the protein, carbohydrates, fat and fibre. A mismatch often means a typing
    /// mistake, though alcohol and sweeteners also cause one.
    public var hasConsistentEnergy: Bool {
        let expected = 4 * proteinGrams + 4 * carbsGrams + 9 * fatGrams + 2 * (nutrients[.fiber] ?? 0)
        return abs(expected - energyKcal) <= max(25, 0.2 * max(expected, energyKcal))
    }

    public func scaled(by factor: Double) throws -> Self {
        try Self(
            energyKcal: energyKcal * factor,
            proteinGrams: proteinGrams * factor,
            carbsGrams: carbsGrams * factor,
            fatGrams: fatGrams * factor,
            nutrients: nutrients.mapValues { $0 * factor }
        )
    }

    /// Adds two amounts. A nutrient stays known only when both sides know it.
    func adding(_ other: Self) throws -> Self {
        try Self(
            energyKcal: energyKcal + other.energyKcal,
            proteinGrams: proteinGrams + other.proteinGrams,
            carbsGrams: carbsGrams + other.carbsGrams,
            fatGrams: fatGrams + other.fatGrams,
            nutrients: nutrients.reduce(into: [:]) { sums, item in
                sums[item.key] = other.nutrients[item.key].map { $0 + item.value }
            }
        )
    }
}
