public import Foundation

/// The bottle the user drinks from, and how many of them make a day.
public struct WaterRoutine: Codable, Equatable, Sendable {
    public static let standard = Self(checkedBottle: 750, bottles: 2)

    public let bottleAmountMillilitres: Int
    public let dailyBottleGoal: Int

    private enum CodingKeys: String, CodingKey {
        case bottleAmountMillilitres, dailyBottleGoal
    }

    public var dailyGoalMillilitres: Int {
        bottleAmountMillilitres * dailyBottleGoal
    }

    public init(bottleAmountMillilitres: Int, dailyBottleGoal: Int) throws {
        guard (1 ... 10000).contains(bottleAmountMillilitres) else {
            throw DomainValidationError.outOfRange(
                field: "bottleAmountMillilitres", value: bottleAmountMillilitres, min: 1, max: 10000
            )
        }
        guard (1 ... 100).contains(dailyBottleGoal) else {
            throw DomainValidationError.outOfRange(
                field: "dailyBottleGoal", value: dailyBottleGoal, min: 1, max: 100
            )
        }
        self.init(checkedBottle: bottleAmountMillilitres, bottles: dailyBottleGoal)
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            bottleAmountMillilitres: container.decode(Int.self, forKey: .bottleAmountMillilitres),
            dailyBottleGoal: container.decode(Int.self, forKey: .dailyBottleGoal)
        )
    }

    private init(checkedBottle: Int, bottles: Int) {
        bottleAmountMillilitres = checkedBottle
        dailyBottleGoal = bottles
    }
}

/// An immutable hydration log with amount, beverage type, time, and source provenance.
public struct WaterIntakeLog: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let amountMillilitres: Int
    public let beverageKind: BeverageKind
    public let loggedAt: Date
    public let source: DataSourceKind

    private enum CodingKeys: String, CodingKey {
        case id, amountMillilitres, beverageKind, loggedAt, source
    }

    public var effectiveHydrationMillilitres: Int {
        beverageKind.effectiveMillilitres(rawAmount: amountMillilitres)
    }

    public init(
        id: UUID = UUID(),
        amountMillilitres: Int,
        beverageKind: BeverageKind = .water,
        loggedAt: Date,
        source: DataSourceKind = .manualEntry
    ) throws {
        guard amountMillilitres > 0 else {
            throw DomainValidationError.nonPositiveAmount(amountMillilitres)
        }
        self.id = id
        self.amountMillilitres = amountMillilitres
        self.beverageKind = beverageKind
        self.loggedAt = loggedAt
        self.source = source
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(UUID.self, forKey: .id)
        let amount = try container.decode(Int.self, forKey: .amountMillilitres)
        let beverage = try container.decode(BeverageKind.self, forKey: .beverageKind)
        let loggedAt = try container.decode(Date.self, forKey: .loggedAt)
        let source = try container.decode(DataSourceKind.self, forKey: .source)
        try self.init(
            id: id,
            amountMillilitres: amount,
            beverageKind: beverage,
            loggedAt: loggedAt,
            source: source
        )
    }
}
