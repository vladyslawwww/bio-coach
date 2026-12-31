public import BioCoachDomain

/// Computed execution status of a single routine item for the reference day.
public enum RoutineItemStatus: Equatable, Sendable {
    case due
    case completedAuto
    case completedManual
    case skipped
    case notDueYet(daysUntilDue: Int)

    public var isDueNow: Bool {
        self == .due
    }

    public var isCompleted: Bool {
        self == .completedAuto || self == .completedManual
    }

    public var isDoneOrSkipped: Bool {
        isCompleted || self == .skipped
    }
}

/// Routine item paired with its live evaluated completion state and concise detail text.
public struct EvaluatedRoutineItem: Identifiable, Equatable, Sendable {
    public let item: RoutineItem
    public let status: RoutineItemStatus
    public let detailText: String

    public var id: String {
        item.id
    }

    public init(item: RoutineItem, status: RoutineItemStatus, detailText: String) {
        self.item = item
        self.status = status
        self.detailText = detailText
    }
}

/// Full routine evaluation for the reference day across Morning, Daytime, and Evening slots.
public struct DailyRoutineEvaluation: Equatable, Sendable {
    public let dayID: String
    public let activeSlot: RoutineSlot
    public let items: [EvaluatedRoutineItem]

    public init(dayID: String, activeSlot: RoutineSlot, items: [EvaluatedRoutineItem]) {
        self.dayID = dayID
        self.activeSlot = activeSlot
        self.items = items
    }

    public func items(for slot: RoutineSlot) -> [EvaluatedRoutineItem] {
        items.filter { $0.item.slot == slot }
    }

    public func actionableItems(for slot: RoutineSlot) -> [EvaluatedRoutineItem] {
        items(for: slot).filter {
            if case .notDueYet = $0.status {
                return false
            }
            return true
        }
    }

    public func dueItems(for slot: RoutineSlot) -> [EvaluatedRoutineItem] {
        items(for: slot).filter(\.status.isDueNow)
    }

    /// Slots with nothing left to do today, which need no reminder.
    public var finishedSlots: Set<RoutineSlot> {
        Set(RoutineSlot.allCases.filter { dueItems(for: $0).isEmpty })
    }

    public var activeSlotDueCount: Int {
        dueItems(for: activeSlot).count
    }

    public var completedCount: Int {
        items.count { $0.status.isCompleted }
    }

    public var totalDueOrDoneToday: Int {
        items.count {
            if case .notDueYet = $0.status {
                return false
            }
            return true
        }
    }
}
