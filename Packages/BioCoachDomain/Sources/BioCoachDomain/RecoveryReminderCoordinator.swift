import Foundation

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
