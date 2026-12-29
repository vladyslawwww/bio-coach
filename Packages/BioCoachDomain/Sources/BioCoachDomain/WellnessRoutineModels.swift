public import Foundation

/// A water bottle amount and daily hydration target the user chooses for quick logging.
public struct WaterRoutine: Codable, Equatable, Sendable {
    public static let defaultDailyGoalMillilitres = 2500
    public static let defaultBottleMillilitres = 750

    public let bottleAmountMillilitres: Int
    public let dailyGoalMillilitres: Int
    public let dailyBottleGoal: Int
    public let cue: RoutineCue?

    private enum CodingKeys: String, CodingKey {
        case bottleAmountMillilitres, dailyGoalMillilitres, dailyBottleGoal, cue
    }

    public init(
        bottleAmountMillilitres: Int,
        dailyGoalMillilitres: Int? = nil,
        dailyBottleGoal: Int? = nil,
        cue: RoutineCue? = nil
    ) throws {
        guard bottleAmountMillilitres > 0 else {
            throw DomainValidationError.nonPositiveAmount(bottleAmountMillilitres)
        }
        let resolvedBottles: Int
        let resolvedGoalMl: Int
        if let dailyBottleGoal {
            guard dailyBottleGoal > 0 else {
                throw DomainValidationError.nonPositiveAmount(dailyBottleGoal)
            }
            let product = bottleAmountMillilitres.multipliedReportingOverflow(by: dailyBottleGoal)
            guard !product.overflow, product.partialValue > 0 else {
                throw DomainValidationError.outOfRange(
                    field: "dailyBottleGoal",
                    value: dailyBottleGoal,
                    min: 1,
                    max: 20
                )
            }
            resolvedBottles = dailyBottleGoal
            resolvedGoalMl = dailyGoalMillilitres ?? product.partialValue
        } else {
            resolvedGoalMl = dailyGoalMillilitres ?? Self.defaultDailyGoalMillilitres
            guard resolvedGoalMl > 0 else {
                throw DomainValidationError.nonPositiveAmount(resolvedGoalMl)
            }
            let quotient = resolvedGoalMl / bottleAmountMillilitres
            let remainder = resolvedGoalMl % bottleAmountMillilitres
            let roundUp = remainder > (bottleAmountMillilitres - 1) / 2
            let computed = (roundUp && quotient < Int.max) ? quotient + 1 : quotient
            resolvedBottles = max(1, computed)
        }
        guard resolvedGoalMl > 0 else {
            throw DomainValidationError.nonPositiveAmount(resolvedGoalMl)
        }
        self.bottleAmountMillilitres = bottleAmountMillilitres
        self.dailyGoalMillilitres = resolvedGoalMl
        self.dailyBottleGoal = resolvedBottles
        self.cue = cue
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let bottle = try container.decode(Int.self, forKey: .bottleAmountMillilitres)
        let goal = try container.decodeIfPresent(Int.self, forKey: .dailyGoalMillilitres)
            ?? Self.defaultDailyGoalMillilitres
        let bottles = try container.decodeIfPresent(Int.self, forKey: .dailyBottleGoal)
        let cue = try container.decodeIfPresent(RoutineCue.self, forKey: .cue)
        try self.init(
            bottleAmountMillilitres: bottle,
            dailyGoalMillilitres: goal,
            dailyBottleGoal: bottles,
            cue: cue
        )
    }
}

/// A cue scheduled relative to a routine anchor, such as a user-defined morning routine.
public struct RoutineCue: Codable, Equatable, Sendable {
    public let anchorID: String
    public let anchorTime: Date
    public let offsetMinutes: Int

    public init(anchorID: String, anchorTime: Date, offsetMinutes: Int) throws {
        let normalizedID = anchorID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedID.isEmpty else { throw DomainValidationError.emptyRoutineAnchorID }
        self.anchorID = normalizedID
        self.anchorTime = anchorTime
        self.offsetMinutes = offsetMinutes
    }

    public var scheduledTime: Date {
        anchorTime.addingTimeInterval(TimeInterval(offsetMinutes * 60))
    }

    public func movingAnchor(to time: Date) throws -> Self {
        try Self(anchorID: anchorID, anchorTime: time, offsetMinutes: offsetMinutes)
    }
}

public enum WaterLogEntryKind: String, Codable, Equatable, Sendable {
    case configuredBottle
    case customAmount
}

/// An immutable hydration log with amount, beverage type, time, and source provenance.
public struct WaterIntakeLog: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let amountMillilitres: Int
    public let beverageKind: BeverageKind
    public let loggedAt: Date
    public let source: DataSourceKind
    public let entryKind: WaterLogEntryKind

    private enum CodingKeys: String, CodingKey {
        case id, amountMillilitres, beverageKind, loggedAt, source, entryKind
    }

    public var effectiveHydrationMillilitres: Int {
        beverageKind.effectiveMillilitres(rawAmount: amountMillilitres)
    }

    public init(
        id: UUID = UUID(),
        amountMillilitres: Int,
        beverageKind: BeverageKind = .water,
        loggedAt: Date,
        source: DataSourceKind = .manualEntry,
        entryKind: WaterLogEntryKind
    ) throws {
        guard amountMillilitres > 0 else {
            throw DomainValidationError.nonPositiveAmount(amountMillilitres)
        }
        self.id = id
        self.amountMillilitres = amountMillilitres
        self.beverageKind = beverageKind
        self.loggedAt = loggedAt
        self.source = source
        self.entryKind = entryKind
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(UUID.self, forKey: .id)
        let amount = try container.decode(Int.self, forKey: .amountMillilitres)
        let beverage = try container.decodeIfPresent(BeverageKind.self, forKey: .beverageKind) ?? .water
        let loggedAt = try container.decode(Date.self, forKey: .loggedAt)
        let source = try container.decode(DataSourceKind.self, forKey: .source)
        let entryKind = try container.decode(WaterLogEntryKind.self, forKey: .entryKind)
        try self.init(
            id: id,
            amountMillilitres: amount,
            beverageKind: beverage,
            loggedAt: loggedAt,
            source: source,
            entryKind: entryKind
        )
    }
}
