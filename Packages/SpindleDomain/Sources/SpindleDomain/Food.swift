public import Foundation

/// A named amount, such as one cup or a whole pack, in the food's own unit.
public struct FoodPortion: Codable, Equatable, Sendable {
    public let name: String
    public let amount: Double

    public init(name: String, amount: Double) throws {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw DomainValidationError.emptyFoodName }
        guard amount.isFinite, amount > 0 else { throw DomainValidationError.invalidFoodAmount }
        self.name = cleaned
        self.amount = amount
    }
}

/// Where a food's facts came from.
public enum FoodOrigin: String, Codable, Equatable, Sendable {
    case label
    case openFoodFacts
    case fitatuImport
    case manual
    case cooked
    /// A published food composition table.
    case referenceTable
    /// Worked out by Coach from a description or photo.
    case estimate
}

/// A product, a loose food or a cooked dish, with facts per 100 g or 100 ml.
public struct Food: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let brand: String?
    public let barcodes: Set<String>
    public let unit: FoodUnit
    public let factsPer100: FoodFacts
    public let portions: [FoodPortion]
    public let origin: FoodOrigin

    public init(
        id: UUID = UUID(),
        name: String,
        brand: String? = nil,
        barcodes: Set<String> = [],
        unit: FoodUnit = .grams,
        factsPer100: FoodFacts,
        portions: [FoodPortion] = [],
        origin: FoodOrigin
    ) throws {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedBrand = brand?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !cleanedName.isEmpty else { throw DomainValidationError.emptyFoodName }
        self.id = id
        self.name = cleanedName
        self.brand = cleanedBrand.isEmpty ? nil : cleanedBrand
        self.barcodes = barcodes
        self.unit = unit
        self.factsPer100 = factsPer100
        self.portions = portions
        self.origin = origin
    }

    /// A dish cooked from weighed ingredients. The cooked weight covers water lost or added.
    public init(
        id: UUID = UUID(),
        cooking name: String,
        from ingredients: [FoodEntry],
        cookedWeightGrams: Double
    ) throws {
        guard let first = ingredients.first, cookedWeightGrams.isFinite, cookedWeightGrams > 0 else {
            throw DomainValidationError.invalidFoodAmount
        }
        let total = try ingredients.dropFirst().reduce(first.facts) { try $0.adding($1.facts) }
        try self.init(
            id: id,
            name: name,
            factsPer100: total.scaled(by: 100 / cookedWeightGrams),
            origin: .cooked
        )
    }
}

/// An amount of food eaten. It keeps its own numbers when the food later changes or is deleted.
public struct FoodEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let foodID: UUID
    public let foodName: String
    public let amount: Double
    public let unit: FoodUnit
    public let facts: FoodFacts
    public let loggedAt: Date
    /// How far off an estimate could be, as a share of its value. `nil` when weighed or stated on a pack.
    public let estimateMargin: Double?

    public init(
        id: UUID = UUID(),
        food: Food,
        amount: Double,
        loggedAt: Date,
        estimateMargin: Double? = nil
    ) throws {
        guard amount.isFinite, amount > 0 else { throw DomainValidationError.invalidFoodAmount }
        if let estimateMargin, !(0 ... 1).contains(estimateMargin) {
            throw DomainValidationError.invalidFoodAmount
        }
        self.id = id
        foodID = food.id
        foodName = food.name
        self.amount = amount
        unit = food.unit
        facts = try food.factsPer100.scaled(by: amount / 100)
        self.loggedAt = loggedAt
        self.estimateMargin = estimateMargin
    }
}
