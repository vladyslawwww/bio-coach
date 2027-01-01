import Foundation

/// Time-of-day routine block shown on the Today focus surface.
public enum RoutineSlot: String, CaseIterable, Codable, Identifiable, Sendable {
    case morning
    case daytime
    case evening

    public var id: String {
        rawValue
    }

    public var title: String {
        switch self {
        case .morning: "Morning"
        case .daytime: "Daytime"
        case .evening: "Evening"
        }
    }

    /// How a sentence names it: "2 left tonight".
    public var moment: String {
        switch self {
        case .morning: "this morning"
        case .daytime: "this afternoon"
        case .evening: "tonight"
        }
    }

    public var sortOrder: Int {
        switch self {
        case .morning: 0
        case .daytime: 1
        case .evening: 2
        }
    }
}

/// Built-in actionable daily or periodic routine item categories.
public enum RoutineItemKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case weighIn
    case bodyMeasurements
    case moodEnergyCheckIn
    case morningSupplements
    case caffeineLog
    case hydrationTarget
    case workoutOrMVS
    case eveningSupplements
    case eveningCloseout

    public var id: String {
        rawValue
    }

    public var defaultTitle: String {
        switch self {
        case .weighIn: "Weigh-in"
        case .bodyMeasurements: "Body measurements"
        case .moodEnergyCheckIn: "Mood & energy"
        case .morningSupplements: "Morning stack"
        case .caffeineLog: "Coffee & caffeine"
        case .hydrationTarget: "Hydration goal"
        case .workoutOrMVS: "Training"
        case .eveningSupplements: "Evening stack"
        case .eveningCloseout: "Evening closeout"
        }
    }

    public var defaultSlot: RoutineSlot {
        switch self {
        case .weighIn, .bodyMeasurements, .moodEnergyCheckIn, .morningSupplements, .caffeineLog:
            .morning
        case .hydrationTarget, .workoutOrMVS:
            .daytime
        case .eveningSupplements, .eveningCloseout:
            .evening
        }
    }

    public var defaultCadenceDays: Int {
        self == .bodyMeasurements ? 14 : 1
    }

    /// The day starts short. These are suggested once a goal needs them or the logs show them.
    var startsOnList: Bool {
        self != .bodyMeasurements && self != .caffeineLog
    }
}

/// Single configurable routine action with time-of-day slot and repeat cadence.
public struct RoutineItem: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let kind: RoutineItemKind
    public let title: String
    public let slot: RoutineSlot
    public let cadenceDays: Int
    public let isEnabled: Bool

    init(uncheckedKind kind: RoutineItemKind) {
        id = kind.rawValue
        self.kind = kind
        title = kind.defaultTitle
        slot = kind.defaultSlot
        cadenceDays = kind.defaultCadenceDays
        isEnabled = kind.startsOnList
    }

    public init(
        id: String? = nil,
        kind: RoutineItemKind,
        title: String? = nil,
        slot: RoutineSlot? = nil,
        cadenceDays: Int? = nil,
        isEnabled: Bool = true
    ) throws {
        let resolvedID = (id ?? kind.rawValue).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !resolvedID.isEmpty else {
            throw DomainValidationError.emptyRoutineItemID
        }
        let resolvedTitle = (title ?? kind.defaultTitle).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !resolvedTitle.isEmpty else {
            throw DomainValidationError.emptyRoutineItemTitle
        }
        let resolvedCadence = cadenceDays ?? kind.defaultCadenceDays
        guard (1 ... 90).contains(resolvedCadence) else {
            throw DomainValidationError.outOfRange(
                field: "cadenceDays",
                value: resolvedCadence,
                min: 1,
                max: 90
            )
        }
        self.id = resolvedID
        self.kind = kind
        self.title = resolvedTitle
        self.slot = slot ?? kind.defaultSlot
        self.cadenceDays = resolvedCadence
        self.isEnabled = isEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, title, slot, cadenceDays, isEnabled
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: container.decode(String.self, forKey: .id),
            kind: container.decode(RoutineItemKind.self, forKey: .kind),
            title: container.decode(String.self, forKey: .title),
            slot: container.decode(RoutineSlot.self, forKey: .slot),
            cadenceDays: container.decode(Int.self, forKey: .cadenceDays),
            isEnabled: container.decode(Bool.self, forKey: .isEnabled)
        )
    }
}

/// Explicit per-day manual completions and zero-shame skips for routine items.
public struct RoutineDayOverride: Codable, Equatable, Sendable {
    public let dayID: String
    public let completedItemIDs: [String]
    public let skippedItemIDs: [String]

    public init(dayID: String, completedItemIDs: [String] = [], skippedItemIDs: [String] = []) {
        self.dayID = dayID
        let completedSet = Set(completedItemIDs)
        let skippedSet = Set(skippedItemIDs).subtracting(completedSet)
        self.completedItemIDs = completedSet.sorted()
        self.skippedItemIDs = skippedSet.sorted()
    }

    public var isEmpty: Bool {
        completedItemIDs.isEmpty && skippedItemIDs.isEmpty
    }
}
