public import Foundation

public struct RecoveryReminderTiming: Sendable {
    public let now: Date
    public let quietHours: RecoveryQuietHours?
    public let snoozedUntil: Date?
    public let calendar: Calendar

    public init(now: Date, quietHours: RecoveryQuietHours?, snoozedUntil: Date?, calendar: Calendar) {
        self.now = now
        self.quietHours = quietHours
        self.snoozedUntil = snoozedUntil
        self.calendar = calendar
    }
}

public struct RecoveryReminderReconciliation: Sendable {
    public let dayID: String
    public let actions: [RecoveryReminderAction]
    public let timing: RecoveryReminderTiming
    public let discreetPreview: Bool
    public let routinePauseIsActive: Bool

    public init(
        dayID: String,
        actions: [RecoveryReminderAction],
        timing: RecoveryReminderTiming,
        discreetPreview: Bool,
        routinePauseIsActive: Bool = false
    ) {
        self.dayID = dayID
        self.actions = actions
        self.timing = timing
        self.discreetPreview = discreetPreview
        self.routinePauseIsActive = routinePauseIsActive
    }
}

public struct RecoveryReminderDelivery: Equatable, Sendable {
    public let identifier: String
    public let dayID: String
    public let schedule: RecoveryReminderSchedule
    public let preview: RecoveryReminderPreview
}

public struct RecoveryReminderLifecycleState: Codable, Equatable, Sendable {
    public let followUpFireDate: Date?
    public let followUpSent: Bool
    public let acknowledged: Bool

    public init(followUpFireDate: Date?, followUpSent: Bool, acknowledged: Bool) {
        self.followUpFireDate = followUpFireDate
        self.followUpSent = followUpSent
        self.acknowledged = acknowledged
    }
}

public protocol RecoveryReminderScheduling: Sendable {
    func schedule(_ delivery: RecoveryReminderDelivery) async throws
    func cancel(identifier: String) async
    func hasDelivered(identifier: String, dayID: String) async -> Bool
}

public protocol RecoveryReminderStateStoring: Sendable {
    func load(dayID: String) async throws -> RecoveryReminderLifecycleState?
    func save(_ state: RecoveryReminderLifecycleState, dayID: String) async throws
    func clear(dayID: String) async throws
}
