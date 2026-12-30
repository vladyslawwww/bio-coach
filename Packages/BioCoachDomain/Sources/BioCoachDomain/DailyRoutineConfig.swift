public import Foundation

/// User-configurable daily routine windows, checklist items, and pillar thresholds.
public struct DailyRoutineConfig: Codable, Equatable, Sendable {
    public let morningStartHour: Int
    public let daytimeStartHour: Int
    public let eveningStartHour: Int
    public let items: [RoutineItem]
    public let pillarThresholds: PillarGoalThresholds

    public static let standard = Self(
        uncheckedMorningStartHour: 5,
        daytimeStartHour: 12,
        eveningStartHour: 18,
        items: RoutineItemKind.allCases.map { RoutineItem(uncheckedKind: $0) },
        pillarThresholds: .standard
    )

    private init(
        uncheckedMorningStartHour: Int,
        daytimeStartHour: Int,
        eveningStartHour: Int,
        items: [RoutineItem],
        pillarThresholds: PillarGoalThresholds
    ) {
        morningStartHour = uncheckedMorningStartHour
        self.daytimeStartHour = daytimeStartHour
        self.eveningStartHour = eveningStartHour
        self.items = items
        self.pillarThresholds = pillarThresholds
    }

    public init(
        morningStartHour: Int = 5,
        daytimeStartHour: Int = 12,
        eveningStartHour: Int = 18,
        items: [RoutineItem] = Self.standard.items,
        pillarThresholds: PillarGoalThresholds = .standard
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
        self.morningStartHour = morningStartHour
        self.daytimeStartHour = daytimeStartHour
        self.eveningStartHour = eveningStartHour
        self.items = items
        self.pillarThresholds = pillarThresholds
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

    public func items(for slot: RoutineSlot, includeDisabled: Bool = false) -> [RoutineItem] {
        items.filter { $0.slot == slot && (includeDisabled || $0.isEnabled) }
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
            pillarThresholds: pillarThresholds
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
