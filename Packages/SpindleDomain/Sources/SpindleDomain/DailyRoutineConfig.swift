public import Foundation

/// User-configurable daily routine windows, checklist items, and pillar thresholds.
public struct DailyRoutineConfig: Codable, Equatable, Sendable {
    public let morningStartHour: Int
    public let daytimeStartHour: Int
    public let eveningStartHour: Int
    public let items: [RoutineItem]
    public let pillarThresholds: PillarGoalThresholds
    public let preferredMVSMinutes: Int

    public static let standard = Self(
        uncheckedMorningStartHour: 5,
        daytimeStartHour: 12,
        eveningStartHour: 18,
        items: RoutineItemKind.allCases.map { RoutineItem(uncheckedKind: $0) },
        pillarThresholds: .standard,
        preferredMVSMinutes: 30
    )

    private enum CodingKeys: String, CodingKey {
        case morningStartHour, daytimeStartHour, eveningStartHour, items, pillarThresholds
        case preferredMVSMinutes
    }

    private init(
        uncheckedMorningStartHour: Int,
        daytimeStartHour: Int,
        eveningStartHour: Int,
        items: [RoutineItem],
        pillarThresholds: PillarGoalThresholds,
        preferredMVSMinutes: Int
    ) {
        morningStartHour = uncheckedMorningStartHour
        self.daytimeStartHour = daytimeStartHour
        self.eveningStartHour = eveningStartHour
        self.items = items
        self.pillarThresholds = pillarThresholds
        self.preferredMVSMinutes = preferredMVSMinutes
    }

    public init(
        morningStartHour: Int = 5,
        daytimeStartHour: Int = 12,
        eveningStartHour: Int = 18,
        items: [RoutineItem] = Self.standard.items,
        pillarThresholds: PillarGoalThresholds = .standard,
        preferredMVSMinutes: Int = 30
    ) throws {
        guard (0 ... 11).contains(morningStartHour) else {
            throw DomainValidationError.outOfRange(
                field: "morningStartHour",
                value: morningStartHour,
                min: 0,
                max: 11
            )
        }
        guard (10 ... 16).contains(daytimeStartHour), daytimeStartHour > morningStartHour else {
            throw DomainValidationError.outOfRange(
                field: "daytimeStartHour",
                value: daytimeStartHour,
                min: max(10, morningStartHour + 1),
                max: 16
            )
        }
        guard (16 ... 23).contains(eveningStartHour), eveningStartHour > daytimeStartHour else {
            throw DomainValidationError.outOfRange(
                field: "eveningStartHour",
                value: eveningStartHour,
                min: max(16, daytimeStartHour + 1),
                max: 23
            )
        }
        guard (10 ... 120).contains(preferredMVSMinutes) else {
            throw DomainValidationError.outOfRange(
                field: "preferredMVSMinutes",
                value: preferredMVSMinutes,
                min: 10,
                max: 120
            )
        }
        guard Set(items.map(\.id)).count == items.count else {
            throw DomainValidationError.emptyRoutineItemID
        }
        self.morningStartHour = morningStartHour
        self.daytimeStartHour = daytimeStartHour
        self.eveningStartHour = eveningStartHour
        self.items = items
        self.pillarThresholds = pillarThresholds
        self.preferredMVSMinutes = preferredMVSMinutes
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            morningStartHour: container.decode(Int.self, forKey: .morningStartHour),
            daytimeStartHour: container.decode(Int.self, forKey: .daytimeStartHour),
            eveningStartHour: container.decode(Int.self, forKey: .eveningStartHour),
            items: container.decode([RoutineItem].self, forKey: .items),
            pillarThresholds: container.decode(PillarGoalThresholds.self, forKey: .pillarThresholds),
            preferredMVSMinutes: container.decode(Int.self, forKey: .preferredMVSMinutes)
        )
    }

    public func replacing(pillarThresholds: PillarGoalThresholds) throws -> Self {
        try Self(
            morningStartHour: morningStartHour,
            daytimeStartHour: daytimeStartHour,
            eveningStartHour: eveningStartHour,
            items: items,
            pillarThresholds: pillarThresholds,
            preferredMVSMinutes: preferredMVSMinutes
        )
    }

    public func activeSlot(at date: Date, calendar: Calendar) -> RoutineSlot {
        let hour = calendar.component(.hour, from: date)
        if hour >= eveningStartHour || hour < morningStartHour {
            return .evening
        }
        if hour >= daytimeStartHour {
            return .daytime
        }
        return .morning
    }

    public func item(kind: RoutineItemKind) -> RoutineItem? {
        items.first { $0.kind == kind }
    }

    public var measurementCadenceDays: Int {
        item(kind: .bodyMeasurements)?.cadenceDays ?? 14
    }

    public func updatingItem(
        id: String,
        cadenceDays: Int? = nil,
        isEnabled: Bool? = nil,
        slot: RoutineSlot? = nil
    ) throws -> Self {
        let updated = try items.map { existing -> RoutineItem in
            guard existing.id == id else { return existing }
            return try RoutineItem(
                id: existing.id,
                kind: existing.kind,
                title: existing.title,
                slot: slot ?? existing.slot,
                cadenceDays: cadenceDays ?? existing.cadenceDays,
                isEnabled: isEnabled ?? existing.isEnabled
            )
        }
        return try Self(
            morningStartHour: morningStartHour,
            daytimeStartHour: daytimeStartHour,
            eveningStartHour: eveningStartHour,
            items: updated,
            pillarThresholds: pillarThresholds,
            preferredMVSMinutes: preferredMVSMinutes
        )
    }
}

/// Local archive holding the routine configuration and per-day completion/skip overrides.
public struct DailyRoutineArchive: Codable, Equatable, Sendable {
    public let config: DailyRoutineConfig
    public let dayOverrides: [String: RoutineDayOverride]

    public static let empty = Self(config: .standard, dayOverrides: [:])

    public init(config: DailyRoutineConfig = .standard, dayOverrides: [String: RoutineDayOverride] = [:]) {
        self.config = config
        self.dayOverrides = dayOverrides
    }

    public func override(for dayID: String) -> RoutineDayOverride {
        dayOverrides[dayID] ?? RoutineDayOverride(dayID: dayID)
    }
}
