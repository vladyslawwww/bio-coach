import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import Testing

// WHITEBOX: Planner tests use synthetic calendar events to verify provider coordination.
@testable import BioCoachCalendarPlanning

@MainActor
@Suite("Recovery consistency")
struct RecoveryConsistencyTests {
    @Test("Recovery and durable undo preserve linked timing and unrelated events")
    func recoveryAndUndoKeepLinkedEventConsistent() async throws {
        let fixture = try await linkedRecoveryPlan()
        let eventId = try #require(fixture.plan.calendarEventId)
        let unrelated = CalendarBusyWindow(
            id: "unrelated-meeting",
            calendarId: "training",
            startDate: fixture.plan.startDate + 7200,
            endDate: fixture.plan.startDate + 10800
        )
        await fixture.source.setBusyWindows([unrelated])
        let shorter = try shorterAlternative(for: fixture.plan)

        await fixture.planner.applyRecovery(fixture.plan, alternative: shorter)

        let changed = try #require(try await fixture.planner.repository.fetchAll().first)
        let change = try #require(try await fixture.planner.repository.fetchChanges().last)
        #expect(changed.startDate == shorter.startDate)
        #expect(changed.durationMinutes == 15)
        #expect(changed.calendarEventId == eventId)
        #expect(await fixture.source.eventWindow(for: eventId)?.startDate == shorter.startDate)

        await fixture.planner.undoRecovery(change)

        #expect(try await fixture.planner.repository.fetchAll() == [fixture.plan])
        #expect(await fixture.source.eventWindow(for: eventId)?.startDate == fixture.plan.startDate)
        #expect(await fixture.source.eventWindow(for: eventId)?.durationMinutes == 60)
        #expect(await fixture.source.ownedEventCount() == 1)
        #expect(try await fixture.source.fetchBusyWindows(
            calendarIds: ["training"],
            startDate: unrelated.startDate,
            endDate: unrelated.endDate
        ) == [unrelated])
    }

    @Test("A failed recovery provider write keeps plan and event timing unchanged")
    func failedRecoveryProviderWriteKeepsState() async throws {
        let fixture = try await linkedRecoveryPlan()
        let eventId = try #require(fixture.plan.calendarEventId)
        let shorter = try shorterAlternative(for: fixture.plan)
        await fixture.source.setShouldThrowError(true)

        await fixture.planner.applyRecovery(fixture.plan, alternative: shorter)

        #expect(try await fixture.planner.repository.fetchAll() == [fixture.plan])
        #expect(try await fixture.planner.repository.fetchChanges().isEmpty)
        #expect(await fixture.source.eventWindow(for: eventId)?.startDate == fixture.plan.startDate)
        #expect(await fixture.source.ownedEventCount() == 1)
        #expect(!fixture.planner.needsRepair)
    }

    @Test("A stale recovery undo leaves the newer linked event and plan intact")
    func staleRecoveryUndoDoesNotChangeEvent() async throws {
        let fixture = try await linkedRecoveryPlan()
        let availability = DateInterval(
            start: Date(timeIntervalSince1970: 1_800_000_000),
            end: Date(timeIntervalSince1970: 1_800_014_400)
        )
        let shorter = try shorterAlternative(for: fixture.plan, availability: availability)
        await fixture.planner.applyRecovery(fixture.plan, alternative: shorter)
        let firstChange = try #require(try await fixture.planner.repository.fetchChanges().last)
        let moved = try #require(try await fixture.planner.repository.fetchAll().first)
        let later = try #require(MissedSessionAlternativePlanner().alternatives(
            for: moved,
            in: availability,
            busy: [],
            now: moved.endDate
        ).first(where: { $0.kind == .later }))
        await fixture.planner.applyRecovery(moved, alternative: later)
        let current = try #require(try await fixture.planner.repository.fetchAll().first)
        let eventId = try #require(current.calendarEventId)
        let currentEvent = await fixture.source.eventWindow(for: eventId)

        await fixture.planner.undoRecovery(firstChange)

        #expect(try await fixture.planner.repository.fetchAll() == [current])
        #expect(await fixture.source.eventWindow(for: eventId) == currentEvent)
        #expect(await fixture.source.ownedEventCount() == 1)
    }

    @Test("Rest and durable undo remove and recreate the linked event")
    func restAndUndoKeepLinkedEventConsistent() async throws {
        let fixture = try await linkedRecoveryPlan()
        let rest = try restAlternative(for: fixture.plan)

        await fixture.planner.applyRecovery(fixture.plan, alternative: rest)

        let change = try #require(try await fixture.planner.repository.fetchChanges().last)
        #expect(try await fixture.planner.repository.fetchAll().isEmpty)
        #expect(await fixture.source.ownedEventCount() == 0)

        await fixture.planner.undoRecovery(change)

        let restored = try #require(try await fixture.planner.repository.fetchAll().first)
        let restoredEventId = try #require(restored.calendarEventId)
        #expect(await fixture.source.eventWindow(for: restoredEventId)?.startDate == fixture.plan.startDate)
        #expect(await fixture.source.ownedEventCount() == 1)
    }

    @Test("An explicit undo of a recorded Calendar deletion restores the lost link")
    func undoOfCalendarDeletionRelinksPlan() async throws {
        let fixture = try await linkedRecoveryPlan()
        let eventId = try #require(fixture.plan.calendarEventId)
        await fixture.source.externallyDeleteOwnedEvent(eventId: eventId, planID: fixture.plan.id)
        try await fixture.planner.recordDeletionSkip(fixture.plan)
        let skip = try #require(try await fixture.planner.repository.fetchChanges().last)
        #expect(skip.after?.calendarEventId == nil)

        await fixture.planner.undoRecovery(skip)

        let restored = try #require(try await fixture.planner.repository.fetchAll().first)
        let restoredEventId = try #require(restored.calendarEventId)
        #expect(restoredEventId != eventId)
        #expect(await fixture.source.eventWindow(for: restoredEventId)?.startDate == fixture.plan.startDate)
        #expect(await fixture.source.ownedEventCount() == 1)
        #expect(try await fixture.planner.repository.fetchChanges().first == skip)
        #expect(!fixture.planner.skippedPlanIDs.contains(fixture.plan.id))
        #expect(fixture.planner.overlapReasons[fixture.plan.id] == nil)
    }

    @Test("A failed rest event deletion restores the durable plan")
    func failedRestDeletionRestoresPlan() async throws {
        let fixture = try await linkedRecoveryPlan()
        let eventId = try #require(fixture.plan.calendarEventId)
        let rest = try restAlternative(for: fixture.plan)
        try await fixture.planner.applyRecovery(
            fixture.plan,
            alternative: shorterAlternative(for: fixture.plan)
        )
        let shortened = try #require(fixture.planner.plans.first)
        let previousChanges = try await fixture.planner.repository.fetchChanges()
        await fixture.source.setShouldThrowError(true)

        await fixture.planner.applyRecovery(shortened, alternative: rest)

        #expect(try await fixture.planner.repository.fetchAll() == [shortened])
        #expect(try await fixture.planner.repository.fetchChanges() == previousChanges)
        #expect(fixture.planner.canUndoLatestChange)
        #expect(await fixture.source.ownedEventCount() == 1)
        #expect(await fixture.source.eventWindow(for: eventId)?.startDate == shortened.startDate)
    }

    @Test("A rejected rest write remains retryable without repair")
    func rejectsRestWriteWithoutRepair() async throws {
        let store = FailingPlanStore()
        let fixture = try await linkedRecoveryPlan(store: store)
        let rest = try restAlternative(for: fixture.plan)
        await store.failNextWrite()

        await fixture.planner.applyRecovery(fixture.plan, alternative: rest)

        #expect(!fixture.planner.needsRepair)
        #expect(try await store.fetchAll() == [fixture.plan])
        #expect(await fixture.source.ownedEventCount() == 1)
        await fixture.planner.applyRecovery(fixture.plan, alternative: rest)
        #expect(try await store.fetchAll().isEmpty)
        #expect(await fixture.source.ownedEventCount() == 0)
    }

    @Test("A failed durable recovery write rolls the owned event back")
    func recoveryLocalWriteFailureRestoresCalendar() async throws {
        let store = FailingPlanStore()
        let fixture = try await linkedRecoveryPlan(store: store)
        let eventId = try #require(fixture.plan.calendarEventId)
        await store.failNextWrite()

        try await fixture.planner.applyRecovery(
            fixture.plan,
            alternative: shorterAlternative(for: fixture.plan)
        )

        #expect(try await store.fetchAll() == [fixture.plan])
        #expect(try await store.fetchChanges().isEmpty)
        #expect(await fixture.source.eventWindow(for: eventId)?.startDate == fixture.plan.startDate)
        #expect(await fixture.source.ownedEventCount() == 1)
    }

    @Test("A failed durable recovery undo restores the current event timing")
    func recoveryUndoLocalWriteFailureRestoresCalendar() async throws {
        let store = FailingPlanStore()
        let fixture = try await linkedRecoveryPlan(store: store)
        try await fixture.planner.applyRecovery(
            fixture.plan,
            alternative: shorterAlternative(for: fixture.plan)
        )
        let change = try #require(try await store.fetchChanges().last)
        let updated = try #require(try await store.fetchAll().first)
        let eventId = try #require(updated.calendarEventId)
        await store.failNextWrite()

        await fixture.planner.undoRecovery(change)

        #expect(try await store.fetchAll() == [updated])
        #expect(await fixture.source.eventWindow(for: eventId)?.startDate == updated.startDate)
        #expect(await fixture.source.eventWindow(for: eventId)?.durationMinutes == updated.durationMinutes)
    }
}

private struct RecoveryFixture {
    let planner: CalendarPlanner
    let source: InMemoryCalendarDataSource
    let plan: PlannedActivityBlock
}

@MainActor
private func linkedRecoveryPlan(
    store: any ActivityPlanStoring = ActivityPlanRepository(file: nil)
) async throws -> RecoveryFixture {
    let source = InMemoryCalendarDataSource(
        status: .authorized,
        calendars: [CalendarSourceInfo(id: "training", title: "Training")]
    )
    let start = Date(timeIntervalSince1970: 1_760_000_000)
    let plan = PlannedActivityBlock(activityKind: .gym, startDate: start, endDate: start + 3600)
    let eventId = try await source.saveOwnedEvent(for: plan, inCalendarId: "training")
    let linked = plan.withCalendarLink(eventId: eventId, calendarId: "training")
    try await store.insert(linked)
    let planner = CalendarPlanner(repository: store, source: source)
    await planner.load()
    return RecoveryFixture(planner: planner, source: source, plan: linked)
}

private func shorterAlternative(
    for plan: PlannedActivityBlock,
    availability: DateInterval = DateInterval(
        start: Date(timeIntervalSince1970: 1_800_000_000),
        end: Date(timeIntervalSince1970: 1_800_003_600)
    )
) throws -> MissedSessionAlternative {
    try #require(MissedSessionAlternativePlanner().alternatives(
        for: plan,
        in: availability,
        busy: [],
        now: Date(timeIntervalSince1970: 1_800_000_000)
    ).first(where: { $0.kind == .shorter }))
}

private func restAlternative(for plan: PlannedActivityBlock) throws -> MissedSessionAlternative {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    return try #require(MissedSessionAlternativePlanner().alternatives(
        for: plan,
        in: DateInterval(start: start, end: start + 300),
        busy: [],
        now: start
    ).first(where: { $0.kind == .rest }))
}
