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

/// Persisted user settings and history for water and supplement routines.
public struct WellnessRoutineSnapshot: Codable, Equatable, Sendable {
    public let waterRoutine: WaterRoutine?
    public let activeSupplementSchedule: SupplementSchedule?
    public let pendingProposal: SupplementChangeProposal?
    public let waterLogs: [WaterIntakeLog]
    public let supplementLogs: [SupplementIntakeLog]
    public let pendingPauseProposal: RoutinePauseProposal?
    public let routinePause: RoutinePause?
    /// Durable chat receipts prevent replaying local intake commands and retain their undo links.
    public let coachMessageReceipts: [WellnessCoachMessageReceipt]?
    /// Evidence signatures for routine proposals the user has declined.
    public let dismissedSupplementProposalKeys: [String]?

    public init(
        waterRoutine: WaterRoutine? = nil,
        activeSupplementSchedule: SupplementSchedule? = nil,
        pendingProposal: SupplementChangeProposal? = nil,
        waterLogs: [WaterIntakeLog] = [],
        supplementLogs: [SupplementIntakeLog] = [],
        pendingPauseProposal: RoutinePauseProposal? = nil,
        routinePause: RoutinePause? = nil,
        coachMessageReceipts: [WellnessCoachMessageReceipt]? = nil,
        dismissedSupplementProposalKeys: [String]? = nil
    ) {
        self.waterRoutine = waterRoutine
        self.activeSupplementSchedule = activeSupplementSchedule
        self.pendingProposal = pendingProposal
        self.waterLogs = waterLogs
        self.supplementLogs = supplementLogs
        self.pendingPauseProposal = pendingPauseProposal
        self.routinePause = routinePause
        self.coachMessageReceipts = coachMessageReceipts
        self.dismissedSupplementProposalKeys = dismissedSupplementProposalKeys
    }
}
