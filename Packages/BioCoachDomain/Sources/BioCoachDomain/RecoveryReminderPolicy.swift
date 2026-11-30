public import Foundation

public struct RecoveryReminderAction: Codable, Equatable, Sendable {
    public enum Destination: Codable, Equatable, Sendable {
        case dailyCheckIn
        case nutritionEvidence
        case recoveryPlan(UUID)
    }

    public let id: String
    public let title: String
    public let priority: Int
    public let usefulUntil: Date
    public let needsFollowUp: Bool
    public let followUpSent: Bool
    public let destination: Destination

    public init(
        id: String,
        title: String,
        priority: Int,
        usefulUntil: Date,
        needsFollowUp: Bool = false,
        followUpSent: Bool = false,
        destination: Destination = .dailyCheckIn
    ) throws {
        guard
            !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            throw DomainValidationError.emptyRecoveryReminderAction
        }
        self.id = id
        self.title = title
        self.priority = priority
        self.usefulUntil = usefulUntil
        self.needsFollowUp = needsFollowUp
        self.followUpSent = followUpSent
        self.destination = destination
    }
}

public struct RecoveryQuietHours: Codable, Equatable, Sendable {
    public let startHour: Int
    public let endHour: Int

    public init(startHour: Int, endHour: Int) {
        self.startHour = min(max(startHour, 0), 23)
        self.endHour = min(max(endHour, 0), 23)
    }

    func end(after date: Date, calendar: Calendar) -> Date? {
        guard startHour != endHour else { return nil }
        let hour = calendar.component(.hour, from: date)
        let isQuiet = startHour < endHour
            ? hour >= startHour && hour < endHour
            : hour >= startHour || hour < endHour
        guard isQuiet else { return date }
        let endDayOffset = startHour > endHour && hour >= startHour ? 1 : 0
        guard
            let day = calendar
                .date(byAdding: .day, value: endDayOffset, to: calendar.startOfDay(for: date))
        else {
            return nil
        }
        return calendar.date(byAdding: .hour, value: endHour, to: day)
    }
}

public struct RecoveryReminderSchedule: Equatable, Sendable {
    public let actionIDs: [String]
    public let fireDate: Date
    public let isFollowUp: Bool
}

public struct RecoveryReminderPreview: Equatable, Sendable {
    public let title = "Bio-Coach"
    public let body: String

    public init(actionCount: Int, discreet: Bool) {
        guard !discreet else {
            body = "You have a Bio-Coach reminder."
            return
        }
        body = actionCount == 1
            ? "One recovery action is ready on Today."
            : "\(actionCount) recovery actions are ready on Today."
    }
}

public enum RecoveryReminderPolicy {
    public static func schedule(
        actions: [RecoveryReminderAction],
        now: Date,
        quietHours: RecoveryQuietHours?,
        snoozedUntil: Date?,
        calendar: Calendar,
        followUp: Bool = false
    ) -> RecoveryReminderSchedule? {
        let ordered = actions
            .filter { $0.usefulUntil > now && (!followUp || ($0.needsFollowUp && !$0.followUpSent)) }
            .sorted { lhs, rhs in
                lhs.priority == rhs.priority ? lhs.id < rhs.id : lhs.priority < rhs.priority
            }
        guard !ordered.isEmpty else { return nil }
        var fireDate = max(now, snoozedUntil ?? now)
        if let quietHours, let opening = quietHours.end(after: fireDate, calendar: calendar) {
            fireDate = max(fireDate, opening)
        }
        let useful = ordered.filter { $0.usefulUntil > fireDate }
        guard !useful.isEmpty else { return nil }
        return RecoveryReminderSchedule(
            actionIDs: useful.map(\.id),
            fireDate: fireDate,
            isFollowUp: followUp
        )
    }
}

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

/// Reconciles current Today actions to one grouped nudge and at most one durable follow-up.
public actor RecoveryReminderCoordinator {
    public static let primaryIdentifier = "biocoach.recovery.same-day"
    public static let followUpIdentifier = "biocoach.recovery.same-day.follow-up"

    private let scheduler: any RecoveryReminderScheduling
    private let stateStore: any RecoveryReminderStateStoring

    public init(
        scheduler: any RecoveryReminderScheduling,
        stateStore: any RecoveryReminderStateStoring
    ) {
        self.scheduler = scheduler
        self.stateStore = stateStore
    }

    @discardableResult
    public func reconcile(_ request: RecoveryReminderReconciliation) async throws
        -> RecoveryReminderSchedule?
    {
        if request.routinePauseIsActive {
            try await cancelAll(dayID: request.dayID)
            return nil
        }
        let state = try await stateStore.load(dayID: request.dayID)
        if state?.acknowledged == true {
            await cancelPendingRequests()
            return nil
        }
        guard let primary = RecoveryReminderPolicy.schedule(
            actions: request.actions,
            now: request.timing.now,
            quietHours: request.timing.quietHours,
            snoozedUntil: request.timing.snoozedUntil,
            calendar: request.timing.calendar
        ) else {
            try await cancelAll(dayID: request.dayID)
            return nil
        }
        try await scheduler.schedule(delivery(
            identifier: Self.primaryIdentifier,
            dayID: request.dayID,
            schedule: primary,
            discreetPreview: request.discreetPreview
        ))
        try await reconcileFollowUp(request, priorState: state, after: primary)
        return primary
    }

    private func reconcileFollowUp(
        _ request: RecoveryReminderReconciliation,
        priorState: RecoveryReminderLifecycleState?,
        after primary: RecoveryReminderSchedule
    ) async throws {
        let state = await followUpState(priorState, dayID: request.dayID, now: request.timing.now)
        guard !state.followUpSent else {
            await scheduler.cancel(identifier: Self.followUpIdentifier)
            try await stateStore.save(state, dayID: request.dayID)
            return
        }
        let followUpAt = state.followUpFireDate ?? primary.fireDate.addingTimeInterval(3 * 3600)
        guard let schedule = RecoveryReminderPolicy.schedule(
            actions: request.actions,
            now: request.timing.now,
            quietHours: request.timing.quietHours,
            snoozedUntil: followUpAt,
            calendar: request.timing.calendar,
            followUp: true
        ) else {
            await scheduler.cancel(identifier: Self.followUpIdentifier)
            try await stateStore.save(
                RecoveryReminderLifecycleState(
                    followUpFireDate: nil,
                    followUpSent: false,
                    acknowledged: false
                ),
                dayID: request.dayID
            )
            return
        }
        try await scheduler.schedule(delivery(
            identifier: Self.followUpIdentifier,
            dayID: request.dayID,
            schedule: schedule,
            discreetPreview: request.discreetPreview
        ))
        try await stateStore.save(
            RecoveryReminderLifecycleState(
                followUpFireDate: schedule.fireDate,
                followUpSent: false,
                acknowledged: false
            ),
            dayID: request.dayID
        )
    }

    private func followUpState(
        _ priorState: RecoveryReminderLifecycleState?,
        dayID: String,
        now: Date
    ) async -> RecoveryReminderLifecycleState {
        var state = priorState ?? RecoveryReminderLifecycleState(
            followUpFireDate: nil,
            followUpSent: false,
            acknowledged: false
        )
        let fireDateHasPassed = state.followUpFireDate.map { $0 <= now } ?? false
        let wasDelivered = await scheduler.hasDelivered(identifier: Self.followUpIdentifier, dayID: dayID)
        if fireDateHasPassed || wasDelivered {
            state = RecoveryReminderLifecycleState(
                followUpFireDate: state.followUpFireDate,
                followUpSent: true,
                acknowledged: state.acknowledged
            )
        }
        return state
    }

    public func acknowledge(dayID: String) async throws {
        let state = try await stateStore.load(dayID: dayID)
        try await stateStore.save(
            RecoveryReminderLifecycleState(
                followUpFireDate: state?.followUpFireDate,
                followUpSent: state?.followUpSent ?? false,
                acknowledged: true
            ),
            dayID: dayID
        )
        await scheduler.cancel(identifier: Self.followUpIdentifier)
        await scheduler.cancel(identifier: Self.primaryIdentifier)
    }

    public func markFollowUpHandled(dayID: String) async throws {
        let state = try await stateStore.load(dayID: dayID)
        try await stateStore.save(
            RecoveryReminderLifecycleState(
                followUpFireDate: state?.followUpFireDate,
                followUpSent: true,
                acknowledged: false
            ),
            dayID: dayID
        )
        await scheduler.cancel(identifier: Self.followUpIdentifier)
    }

    public func cancelAll(dayID: String) async throws {
        let previous = try await stateStore.load(dayID: dayID)
        let followUpWasDelivered = await scheduler.hasDelivered(
            identifier: Self.followUpIdentifier,
            dayID: dayID
        )
        await cancelPendingRequests()
        try await stateStore.save(
            RecoveryReminderLifecycleState(
                followUpFireDate: nil,
                followUpSent: followUpWasDelivered || previous?.followUpSent == true,
                acknowledged: previous?.acknowledged ?? false
            ),
            dayID: dayID
        )
    }

    private func cancelPendingRequests() async {
        await scheduler.cancel(identifier: Self.primaryIdentifier)
        await scheduler.cancel(identifier: Self.followUpIdentifier)
    }

    private func delivery(
        identifier: String,
        dayID: String,
        schedule: RecoveryReminderSchedule,
        discreetPreview: Bool
    ) -> RecoveryReminderDelivery {
        RecoveryReminderDelivery(
            identifier: identifier,
            dayID: dayID,
            schedule: schedule,
            preview: RecoveryReminderPreview(
                actionCount: schedule.actionIDs.count,
                discreet: discreetPreview
            )
        )
    }
}
