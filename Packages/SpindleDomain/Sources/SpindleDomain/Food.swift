public import Foundation

/// A named amount, such as one cup or a whole pack, in the food's own unit.
public struct FoodPortion: Codable, Hashable, Sendable {
    public let name: String
    public let amount: Double

    public init(name: String, amount: Double) throws {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw DomainValidationError.emptyFoodName }
        guard amount.isFinite, amount > 0 else { throw DomainValidationError.invalidFoodAmount }
        self.name = cleaned
        self.amount = amount
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            name: values.decode(String.self, forKey: .name),
            amount: values.decode(Double.self, forKey: .amount)
        )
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
    /// Worked out by Clew from a description or photo.
    case estimate
}

/// A product, a loose food or a cooked dish, with facts for `unit.basis`: 100 g, 100 ml or one serving.
public struct Food: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let name: String
    public let brand: String?
    public let barcodes: Set<String>
    public let unit: FoodUnit
    public let facts: FoodFacts
    public let portions: [FoodPortion]
    public let origin: FoodOrigin
    /// How far off estimated facts could be, as a share of their value. `nil` when not estimated.
    public let estimateMargin: Double?

    public init(
        id: UUID = UUID(),
        name: String,
        brand: String? = nil,
        barcodes: Set<String> = [],
        unit: FoodUnit = .grams,
        facts: FoodFacts,
        portions: [FoodPortion] = [],
        origin: FoodOrigin,
        estimateMargin: Double? = nil
    ) throws {
        try Self.validate(margin: estimateMargin)
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedBrand = brand?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !cleanedName.isEmpty else { throw DomainValidationError.emptyFoodName }
        self.id = id
        self.name = cleanedName
        self.brand = cleanedBrand.isEmpty ? nil : cleanedBrand
        self.barcodes = barcodes
        self.unit = unit
        self.facts = facts
        self.portions = portions
        self.origin = origin
        self.estimateMargin = estimateMargin
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: values.decode(UUID.self, forKey: .id),
            name: values.decode(String.self, forKey: .name),
            brand: values.decodeIfPresent(String.self, forKey: .brand),
            barcodes: values.decode(Set<String>.self, forKey: .barcodes),
            unit: values.decode(FoodUnit.self, forKey: .unit),
            facts: values.decode(FoodFacts.self, forKey: .facts),
            portions: values.decode([FoodPortion].self, forKey: .portions),
            origin: values.decode(FoodOrigin.self, forKey: .origin),
            estimateMargin: values.decodeIfPresent(Double.self, forKey: .estimateMargin)
        )
    }

    static func validate(margin: Double?) throws {
        if let margin, !(0 ... 1).contains(margin) {
            throw DomainValidationError.invalidFoodAmount
        }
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
        // Only water can cook away. Rounding on packs may add a little.
        guard total.proteinGrams + total.carbsGrams + total.fatGrams <= 1.05 * cookedWeightGrams else {
            throw DomainValidationError.invalidFoodAmount
        }
        let uncertain = FoodTotals(ingredients).energyMarginKcal
        try self.init(
            id: id,
            name: name,
            facts: total.scaled(by: 100 / cookedWeightGrams),
            portions: [FoodPortion(name: "whole dish", amount: cookedWeightGrams)],
            origin: .cooked,
            estimateMargin: uncertain > 0 ? min(1, uncertain / total.energyKcal) : nil
        )
    }
}

/// An amount of food eaten. It keeps its own numbers when the food later changes or is deleted.
public struct FoodEntry: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let foodID: UUID
    public let foodName: String
    public let amount: Double
    public let unit: FoodUnit
    public let facts: FoodFacts
    public let loggedAt: Date
    /// How far off the facts could be, as a share of their value, from guessing the food, the amount or
    /// both. `nil` when weighed and stated on a pack.
    public let estimateMargin: Double?
    public let source: DataSourceKind
    /// The day (`yyyy-MM-dd`) in the diary this was imported from, while it is still an exact copy. The
    /// phone's time zone can change, so `loggedAt` cannot tell. `nil` once corrected or logged here.
    public let diaryDay: String?

    public init(
        id: UUID = UUID(),
        food: Food,
        amount: Double,
        loggedAt: Date,
        estimateMargin: Double? = nil,
        source: DataSourceKind = .manualEntry,
        diaryDay: String? = nil
    ) throws {
        guard amount.isFinite, amount > 0 else { throw DomainValidationError.invalidFoodAmount }
        try Food.validate(margin: estimateMargin)
        self.id = id
        foodID = food.id
        foodName = food.name
        self.amount = amount
        unit = food.unit
        facts = try food.facts.scaled(by: amount / food.unit.basis)
        self.loggedAt = loggedAt
        let margins = [food.estimateMargin, estimateMargin].compactMap(\.self)
        self.estimateMargin = margins.isEmpty ? nil : min(1, margins.reduce(0, +))
        self.source = source
        self.diaryDay = diaryDay
    }

    /// The same food with another amount or time. Keeps the numbers it was logged with.
    public func changing(amount: Double, loggedAt: Date) throws -> Self {
        if amount == self.amount {
            return Self(moving: self, to: loggedAt)
        }
        return try Self(id: id, food: food(), amount: amount, loggedAt: loggedAt, source: source)
    }

    private init(moving entry: Self, to loggedAt: Date) {
        id = entry.id
        foodID = entry.foodID
        foodName = entry.foodName
        amount = entry.amount
        unit = entry.unit
        facts = entry.facts
        self.loggedAt = loggedAt
        estimateMargin = entry.estimateMargin
        source = entry.source
        diaryDay = nil
    }

    /// The food as it was when logged, without its barcode and portions.
    public func food() throws -> Food {
        try Food(
            id: foodID,
            name: foodName,
            unit: unit,
            facts: facts.scaled(by: unit.basis / amount),
            origin: .manual,
            estimateMargin: estimateMargin
        )
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        foodID = try values.decode(UUID.self, forKey: .foodID)
        foodName = try values.decode(String.self, forKey: .foodName)
        amount = try values.decode(Double.self, forKey: .amount)
        unit = try values.decode(FoodUnit.self, forKey: .unit)
        facts = try values.decode(FoodFacts.self, forKey: .facts)
        loggedAt = try values.decode(Date.self, forKey: .loggedAt)
        estimateMargin = try values.decodeIfPresent(Double.self, forKey: .estimateMargin)
        source = try values.decode(DataSourceKind.self, forKey: .source)
        diaryDay = try values.decodeIfPresent(String.self, forKey: .diaryDay)
        guard amount.isFinite, amount > 0 else { throw DomainValidationError.invalidFoodAmount }
        try Food.validate(margin: estimateMargin)
        guard !foodName.allSatisfy(\.isWhitespace) else { throw DomainValidationError.emptyFoodName }
    }
}
