import BioCoachDomain
import Foundation
import Testing

private actor FakeRecoveryReminderScheduler: RecoveryReminderScheduling {
    private(set) var pending: [String: RecoveryReminderDelivery] = [:]
    private var delivered: Set<String> = []

    func schedule(_ delivery: RecoveryReminderDelivery) async throws {
        pending[delivery.identifier] = delivery
    }

    func cancel(identifier: String) async {
        pending.removeValue(forKey: identifier)
    }

    func hasDelivered(identifier: String, dayID: String) async -> Bool {
        delivered.contains(identifier)
    }

    func markDelivered(identifier: String) {
        delivered.insert(identifier)
        pending.removeValue(forKey: identifier)
    }

    func dismiss(identifier: String) {
        pending.removeValue(forKey: identifier)
    }

    func request(identifier: String) -> RecoveryReminderDelivery? {
        pending[identifier]
    }

    func pendingCount() -> Int {
        pending.count
    }
}

private actor FakeRecoveryReminderStateStore: RecoveryReminderStateStoring {
    private var states: [String: RecoveryReminderLifecycleState] = [:]

    func load(dayID: String) async throws -> RecoveryReminderLifecycleState? {
        states[dayID]
    }

    func save(_ state: RecoveryReminderLifecycleState, dayID: String) async throws {
        states[dayID] = state
    }

    func clear(dayID: String) async throws {
        states.removeValue(forKey: dayID)
    }
}

private struct FakeReminderHarness {
    let coordinator: RecoveryReminderCoordinator
    let scheduler: FakeRecoveryReminderScheduler
    let stateStore: FakeRecoveryReminderStateStore
}

@Suite("Recovery reminder lifecycle")
struct RecoveryReminderCoordinatorTests {
    @Test("Quiet hours include their configured start hour")
    func recoveryReminderIsHeldAtQuietHoursStart() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let now = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 16, hour: 22)))
        let action = try RecoveryReminderAction(
            id: "walk",
            title: "Take a walk",
            priority: 1,
            usefulUntil: now.addingTimeInterval(12 * 3600)
        )
        let tieAction = try RecoveryReminderAction(
            id: "alpha",
            title: "Stretch",
            priority: 1,
            usefulUntil: now.addingTimeInterval(12 * 3600)
        )

        let result = RecoveryReminderPolicy.schedule(
            actions: [action, tieAction],
            now: now,
            quietHours: RecoveryQuietHours(startHour: 22, endHour: 7),
            snoozedUntil: nil,
            calendar: calendar
        )

        let quietHoursEnd = calendar.date(from: DateComponents(year: 2027, month: 1, day: 17, hour: 7))
        #expect(result?.fireDate == quietHoursEnd)
        #expect(result?.actionIDs == ["alpha", "walk"])
    }

    @Test("AC-1 groups Today actions and schedules only incomplete evidence for follow-up")
    func groupsPrimaryAndFollowUp() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let (actions, evidence) = try makeActions(now: now)
        let harness = makeCoordinator()
        try await harness.coordinator.reconcile(request(actions: actions, now: now))

        #expect(await harness.scheduler.request(identifier: RecoveryReminderCoordinator.primaryIdentifier)?
            .schedule
            .actionIDs == [
                "nutrition-evidence",
                "recovery-plan-1",
            ])
        #expect(await harness.scheduler.request(identifier: RecoveryReminderCoordinator.followUpIdentifier)?
            .schedule
            .actionIDs == [
                evidence.id,
            ])
    }

    @Test("AC-1 restores one follow-up after relaunch and cancels on delivery or resolution")
    func restoresAndCancelsLifecycle() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let (actions, _) = try makeActions(now: now)
        let harness = makeCoordinator()
        try await harness.coordinator.reconcile(request(actions: actions, now: now))
        let relaunch = RecoveryReminderCoordinator(
            scheduler: harness.scheduler,
            stateStore: harness.stateStore
        )
        try await relaunch.reconcile(request(actions: actions, now: now.addingTimeInterval(60)))
        #expect(await harness.scheduler.pendingCount() == 2)
        #expect(await harness.scheduler
            .request(identifier: RecoveryReminderCoordinator.followUpIdentifier) != nil)

        await harness.scheduler.dismiss(identifier: RecoveryReminderCoordinator.followUpIdentifier)
        try await relaunch.reconcile(request(actions: actions, now: now.addingTimeInterval(4 * 3600)))
        #expect(await harness.scheduler
            .request(identifier: RecoveryReminderCoordinator.followUpIdentifier) == nil)

        try await relaunch.reconcile(request(actions: [], now: now.addingTimeInterval(5 * 3600)))
        #expect(await harness.scheduler
            .request(identifier: RecoveryReminderCoordinator.primaryIdentifier) == nil)
    }

    @Test("A follow-up at its fire time is recorded as sent")
    func followUpAtFireTimeIsNotScheduledAgain() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let (actions, _) = try makeActions(now: now)
        let harness = makeCoordinator()
        try await harness.stateStore.save(
            RecoveryReminderLifecycleState(
                followUpFireDate: now,
                followUpSent: false,
                acknowledged: false
            ),
            dayID: "2027-01-15"
        )

        try await harness.coordinator.reconcile(request(actions: actions, now: now))

        #expect(await harness.scheduler
            .request(identifier: RecoveryReminderCoordinator.followUpIdentifier) == nil)
        #expect(try await harness.stateStore.load(dayID: "2027-01-15")?.followUpSent == true)
    }

    @Test("AC-1 opening Today acknowledges the nudge and prevents relaunch duplicates")
    func acknowledgementCancelsPendingRequests() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let (actions, _) = try makeActions(now: now)
        let harness = makeCoordinator()
        try await harness.coordinator.reconcile(request(actions: actions, now: now))
        try await harness.coordinator.acknowledge(dayID: "2027-01-15")
        let relaunched = RecoveryReminderCoordinator(
            scheduler: harness.scheduler,
            stateStore: harness.stateStore
        )
        try await relaunched.reconcile(request(actions: actions, now: now.addingTimeInterval(60)))
        #expect(await harness.scheduler.pendingCount() == 0)
    }

    @Test("AC-1: An active routine pause cancels queued reminders and stale action deliveries")
    func activeRoutinePauseCancelsQueuedActions() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let (actions, _) = try makeActions(now: now)
        let harness = makeCoordinator()
        try await harness.coordinator.reconcile(request(actions: actions, now: now))
        try await harness.coordinator.reconcile(RecoveryReminderReconciliation(
            dayID: "2027-01-15",
            actions: actions,
            timing: RecoveryReminderTiming(
                now: now + 60,
                quietHours: nil,
                snoozedUntil: nil,
                calendar: Calendar(identifier: .gregorian)
            ),
            discreetPreview: false,
            routinePauseIsActive: true
        ))

        #expect(await harness.scheduler.pendingCount() == 0)
        // Freshly invalidated evidence after pause ends keeps stale queued actions suppressed.
        #expect(try await harness.coordinator.reconcile(request(actions: [], now: now + 120)) == nil)
        #expect(await harness.scheduler.pendingCount() == 0)
        // Freshly valid actions after pause ends schedule normally.
        #expect(try await harness.coordinator.reconcile(request(actions: actions, now: now + 180)) != nil)
    }

    @Test("AC-1 (#61): snoozed reminder whose usefulness ends exactly at fireDate is dropped")
    func dropsActionExpiringExactlyAtSnoozedFireDate() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let snoozedUntil = now.addingTimeInterval(1800)
        let action = try RecoveryReminderAction(
            id: "boundary-action",
            title: "Log check-in",
            priority: 1,
            usefulUntil: snoozedUntil
        )

        let schedule = RecoveryReminderPolicy.schedule(
            actions: [action],
            now: now,
            quietHours: nil,
            snoozedUntil: snoozedUntil,
            calendar: Calendar(identifier: .gregorian)
        )

        #expect(schedule == nil)
    }

    private func makeActions(now: Date) throws
        -> (all: [RecoveryReminderAction], evidence: RecoveryReminderAction)
    {
        let evidence = try RecoveryReminderAction(
            id: "nutrition-evidence",
            title: "Review nutrition evidence",
            priority: 1,
            usefulUntil: now.addingTimeInterval(12 * 3600),
            needsFollowUp: true
        )
        let recovery = try RecoveryReminderAction(
            id: "recovery-plan-1",
            title: "Choose a recovery plan",
            priority: 2,
            usefulUntil: now.addingTimeInterval(12 * 3600)
        )
        return ([evidence, recovery], evidence)
    }

    private func makeCoordinator() -> FakeReminderHarness {
        let scheduler = FakeRecoveryReminderScheduler()
        let stateStore = FakeRecoveryReminderStateStore()
        return FakeReminderHarness(
            coordinator: RecoveryReminderCoordinator(scheduler: scheduler, stateStore: stateStore),
            scheduler: scheduler,
            stateStore: stateStore
        )
    }

    private func request(actions: [RecoveryReminderAction], now: Date) -> RecoveryReminderReconciliation {
        RecoveryReminderReconciliation(
            dayID: "2027-01-15",
            actions: actions,
            timing: RecoveryReminderTiming(
                now: now,
                quietHours: nil,
                snoozedUntil: nil,
                calendar: Calendar(identifier: .gregorian)
            ),
            discreetPreview: false
        )
    }
}
