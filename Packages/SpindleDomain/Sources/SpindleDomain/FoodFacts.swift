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
public struct FoodFacts: Codable, Hashable, Sendable {
    /// Far above any real meal. More is a typing mistake or a damaged file.
    private static let largestAmount = 1_000_000.0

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
        guard values.allSatisfy((0 ... Self.largestAmount).contains) else {
            throw DomainValidationError.invalidFoodFacts
        }
        self.energyKcal = energyKcal
        self.proteinGrams = proteinGrams
        self.carbsGrams = carbsGrams
        self.fatGrams = fatGrams
        self.nutrients = nutrients
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            energyKcal: values.decode(Double.self, forKey: .energyKcal),
            proteinGrams: values.decode(Double.self, forKey: .proteinGrams),
            carbsGrams: values.decode(Double.self, forKey: .carbsGrams),
            fatGrams: values.decode(Double.self, forKey: .fatGrams),
            nutrients: values.decode([Nutrient: Double].self, forKey: .nutrients)
        )
    }

    /// Whether the energy fits the protein, carbohydrates, fat and fibre. A mismatch often means a typing
    /// mistake, though alcohol and sweeteners also cause one. `nil` when unknown fibre could explain it.
    public var hasConsistentEnergy: Bool? {
        let fiber = nutrients[.fiber]
        let expected = contentsKcal
        if abs(expected - energyKcal) <= max(25, 0.2 * max(expected, energyKcal)) {
            return true
        }
        return fiber == nil && energyKcal > expected ? nil : false
    }

    /// Energy that protein, carbohydrates, fat and fibre give by the EU factors.
    public var contentsKcal: Double {
        4 * proteinGrams + 4 * carbsGrams + 9 * fatGrams + 2 * (nutrients[.fiber] ?? 0)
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
