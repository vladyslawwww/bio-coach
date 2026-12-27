import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

private actor IntegratedRecoveryReminderScheduler: RecoveryReminderScheduling {
    private(set) var pending: [String: RecoveryReminderDelivery] = [:]
    private var delivered: Set<String> = []

    func schedule(_ delivery: RecoveryReminderDelivery) async throws {
        pending[delivery.identifier] = delivery
    }

    func cancel(identifier: String) async {
        pending.removeValue(forKey: identifier)
    }

    func hasDelivered(identifier: String, dayID: String) async -> Bool {
        delivered.contains("\(dayID):\(identifier)")
    }

    func request(_ identifier: String) -> RecoveryReminderDelivery? {
        pending[identifier]
    }

    func pendingCount() -> Int {
        pending.count
    }
}

private actor IntegratedRecoveryReminderState: RecoveryReminderStateStoring {
    private var values: [String: RecoveryReminderLifecycleState] = [:]

    func load(dayID: String) async throws -> RecoveryReminderLifecycleState? {
        values[dayID]
    }

    func save(_ state: RecoveryReminderLifecycleState, dayID: String) async throws {
        values[dayID] = state
    }

    func clear(dayID: String) async throws {
        values.removeValue(forKey: dayID)
    }
}

private struct IntegratedReminderHarness {
    let coordinator: RecoveryReminderCoordinator
    let scheduler: IntegratedRecoveryReminderScheduler
    let stateStore: IntegratedRecoveryReminderState
}

private struct ReminderFixture {
    let now: Date
    let calendar: Calendar
    let plan: PlannedActivityBlock
    let nutrition: DailyNutrition
    let source = RecoveryReminderActionSource()

    func actions(
        checkInComplete: Bool = false,
        nutritionReviewed: Bool = false,
        planChanges: [ActivityPlanChange] = []
    ) throws -> [RecoveryReminderAction] {
        let input = RecoveryReminderActionSourceInput(
            now: now,
            calendar: calendar,
            evidence: RecoveryReminderEvidenceState(
                dailyCheckInComplete: checkInComplete,
                nutrition: nutrition,
                nutritionReviewed: nutritionReviewed,
                skippedActionIDs: []
            ),
            planning: RecoveryReminderPlanningState(
                plans: [plan],
                planChanges: planChanges,
                workouts: []
            )
        )
        return try source.actions(for: input)
    }

    func request(_ actions: [RecoveryReminderAction], now: Date? = nil) -> RecoveryReminderReconciliation {
        RecoveryReminderReconciliation(
            dayID: "2027-01-15",
            actions: actions,
            timing: RecoveryReminderTiming(
                now: now ?? self.now,
                quietHours: nil,
                snoozedUntil: nil,
                calendar: calendar
            ),
            discreetPreview: false
        )
    }
}

@Suite("Integrated recovery reminders")
struct RecoveryReminderIntegrationTests {
    @Test("AC-1 groups Today, recovery, and evidence items and restores one follow-up on relaunch")
    func actionSourceSchedulesGroupedActions() async throws {
        let fixture = fixture()
        let actions = try fixture.actions()
        let harness = makeHarness()
        try await harness.coordinator.reconcile(fixture.request(actions))

        #expect(actions.map(\.id) == [
            "recovery-plan-\(fixture.plan.id.uuidString)",
            "daily-check-in",
            "nutrition-evidence",
        ])
        #expect(await harness.scheduler.request(RecoveryReminderCoordinator.primaryIdentifier)?.schedule
            .actionIDs == actions.map(\.id))
        #expect(await harness.scheduler.request(RecoveryReminderCoordinator.followUpIdentifier)?.schedule
            .actionIDs == [
                "nutrition-evidence",
            ])

        let relaunched = RecoveryReminderCoordinator(
            scheduler: harness.scheduler,
            stateStore: harness.stateStore
        )
        try await relaunched.reconcile(fixture.request(actions, now: fixture.now.addingTimeInterval(60)))
        #expect(await harness.scheduler.pendingCount() == 2)
    }

    @Test("AC-1 completion, evidence review, and recovery skip cancel pending reminders")
    func resolvedTodayStateCancelsReminders() async throws {
        let fixture = fixture()
        let harness = makeHarness()
        try await harness.coordinator.reconcile(fixture.request(fixture.actions()))
        let skipped = ActivityPlanChange(
            planID: fixture.plan.id,
            before: fixture.plan,
            after: nil,
            reason: "Recorded this workout as skipped.",
            changedAt: fixture.now
        )
        let actions = try fixture.actions(
            checkInComplete: true,
            nutritionReviewed: true,
            planChanges: [skipped]
        )
        try await harness.coordinator.reconcile(fixture.request(actions))
        #expect(actions.isEmpty)
        #expect(await harness.scheduler.pendingCount() == 0)

        let undo = ActivityPlanChange(
            planID: fixture.plan.id,
            before: fixture.plan,
            after: fixture.plan,
            reason: "Restored this workout plan.",
            changedAt: fixture.now,
            undoesChangeID: skipped.id
        )
        let restored = try fixture.actions(
            checkInComplete: true,
            nutritionReviewed: true,
            planChanges: [skipped, undo]
        )
        try await harness.coordinator.reconcile(fixture.request(restored))
        #expect(restored.map(\.id) == ["recovery-plan-\(fixture.plan.id.uuidString)"])
    }

    @Test("AC-1 (#68): Evidence resolved during a routine pause stays suppressed on resume")
    func routinePauseEndSuppressesEvidenceResolvedDuringPause() async throws {
        let fixture = fixture()
        let harness = makeHarness()
        let initialActions = try fixture.actions()
        try await harness.coordinator.reconcile(fixture.request(initialActions))
        #expect(await harness.scheduler.pendingCount() == 2)

        let pausedRequest = RecoveryReminderReconciliation(
            dayID: "2027-01-15",
            actions: initialActions,
            timing: RecoveryReminderTiming(
                now: fixture.now.addingTimeInterval(60),
                quietHours: nil,
                snoozedUntil: nil,
                calendar: fixture.calendar
            ),
            discreetPreview: false,
            routinePauseIsActive: true
        )
        try await harness.coordinator.reconcile(pausedRequest)
        #expect(await harness.scheduler.pendingCount() == 0)

        let skipped = ActivityPlanChange(
            planID: fixture.plan.id,
            before: fixture.plan,
            after: nil,
            reason: "Recorded this workout as skipped.",
            changedAt: fixture.now.addingTimeInterval(90)
        )
        let resumedActions = try fixture.actions(
            checkInComplete: true,
            nutritionReviewed: true,
            planChanges: [skipped]
        )
        try await harness.coordinator.reconcile(
            fixture.request(resumedActions, now: fixture.now.addingTimeInterval(120))
        )
        #expect(resumedActions.isEmpty)
        #expect(await harness.scheduler.pendingCount() == 0)
    }

    private func fixture() -> ReminderFixture {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let plan = PlannedActivityBlock(
            activityKind: .gym,
            startDate: now.addingTimeInterval(-7200),
            endDate: now.addingTimeInterval(-3600)
        )
        let nutrition = DailyNutrition(
            caloriesKcal: 800,
            proteinGrams: 30,
            carbsGrams: 40,
            fatGrams: 10,
            targetCaloriesKcal: 2000,
            targetProteinGrams: 140,
            reportedFields: [.protein]
        )
        return ReminderFixture(now: now, calendar: calendar, plan: plan, nutrition: nutrition)
    }

    private func makeHarness() -> IntegratedReminderHarness {
        let scheduler = IntegratedRecoveryReminderScheduler()
        let stateStore = IntegratedRecoveryReminderState()
        return IntegratedReminderHarness(
            coordinator: RecoveryReminderCoordinator(scheduler: scheduler, stateStore: stateStore),
            scheduler: scheduler,
            stateStore: stateStore
        )
    }
}
