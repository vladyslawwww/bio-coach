public import Foundation

/// A durable Coach message receipt keeps local retry and undo identities together.
public struct WellnessCoachMessageReceipt: Codable, Equatable, Sendable {
    public let messageID: UUID
    public let waterLogIDs: [UUID]
    public let supplementLogIDs: [UUID]

    public init(messageID: UUID, waterLogIDs: [UUID], supplementLogIDs: [UUID]) {
        self.messageID = messageID
        self.waterLogIDs = waterLogIDs
        self.supplementLogIDs = supplementLogIDs
    }
}

/// Persisted user settings and history for water, caffeine, and supplement routines.
public struct WellnessRoutineSnapshot: Codable, Equatable, Sendable {
    public let waterRoutine: WaterRoutine?
    public let activeSupplementSchedule: SupplementSchedule?
    /// Multi-supplement timed stack (Morning, With Meal, Pre-Workout, Evening).
    public let supplementStack: [SupplementSchedule]?
    public let pendingProposal: SupplementChangeProposal?
    public let waterLogs: [WaterIntakeLog]
    public let supplementLogs: [SupplementIntakeLog]
    public let caffeineLogs: [CaffeineIntakeLog]?
    public let caffeinePolicy: CaffeinePolicy?
    public let pendingPauseProposal: RoutinePauseProposal?
    public let routinePause: RoutinePause?
    /// Durable chat receipts prevent replaying local intake commands and retain their undo links.
    public let coachMessageReceipts: [WellnessCoachMessageReceipt]?
    /// Evidence signatures for routine proposals the user has declined.
    public let dismissedSupplementProposalKeys: [String]?

    public var allCaffeineLogs: [CaffeineIntakeLog] {
        (caffeineLogs ?? []).sorted { $0.loggedAt < $1.loggedAt }
    }

    public var effectiveCaffeinePolicy: CaffeinePolicy {
        caffeinePolicy ?? .defaultPolicy
    }

    /// Unified sorted view of all configured supplements with one authoritative schedule per ID.
    public var allSupplements: [SupplementSchedule] {
        var byID: [UUID: SupplementSchedule] = [:]
        for item in supplementStack ?? [] {
            byID[item.id] = item
        }
        if let active = activeSupplementSchedule {
            byID[active.id] = active
        }
        return byID.values.sorted {
            if $0.timingSlot.sortOrder != $1.timingSlot.sortOrder {
                let order = [$0.timingSlot.sortOrder, $1.timingSlot.sortOrder].sorted()
                return order.first == $0.timingSlot.sortOrder
            }
            if $0.scheduledMinuteOfDay != $1.scheduledMinuteOfDay {
                let minutes = [$0.scheduledMinuteOfDay, $1.scheduledMinuteOfDay].sorted()
                return minutes.first == $0.scheduledMinuteOfDay
            }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    public init(
        waterRoutine: WaterRoutine? = nil,
        activeSupplementSchedule: SupplementSchedule? = nil,
        supplementStack: [SupplementSchedule]? = nil,
        pendingProposal: SupplementChangeProposal? = nil,
        waterLogs: [WaterIntakeLog] = [],
        supplementLogs: [SupplementIntakeLog] = [],
        caffeineLogs: [CaffeineIntakeLog]? = nil,
        caffeinePolicy: CaffeinePolicy? = nil,
        pendingPauseProposal: RoutinePauseProposal? = nil,
        routinePause: RoutinePause? = nil,
        coachMessageReceipts: [WellnessCoachMessageReceipt]? = nil,
        dismissedSupplementProposalKeys: [String]? = nil
    ) {
        self.waterRoutine = waterRoutine
        self.activeSupplementSchedule = activeSupplementSchedule
        self.supplementStack = supplementStack
        self.pendingProposal = pendingProposal
        self.waterLogs = waterLogs
        self.supplementLogs = supplementLogs
        self.caffeineLogs = caffeineLogs
        self.caffeinePolicy = caffeinePolicy
        self.pendingPauseProposal = pendingPauseProposal
        self.routinePause = routinePause
        self.coachMessageReceipts = coachMessageReceipts
        self.dismissedSupplementProposalKeys = dismissedSupplementProposalKeys
    }
}
