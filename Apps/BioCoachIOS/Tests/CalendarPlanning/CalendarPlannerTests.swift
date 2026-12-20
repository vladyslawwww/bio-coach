import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import Testing

// WHITEBOX: The planner is internal to the application. Tests exercise its screen actions.
@testable import BioCoachCalendarPlanning

@MainActor
@Suite("FAC-5 linked plans")
struct CalendarPlannerTests {
    @Test("A failed EventKit write preserves the original plan and allows retry", arguments: [false, true])
    func retriesLinkedEdit(convert: Bool) async throws {
        let fixture = try await linkedPlan()
        let planner = fixture.planner
        let source = fixture.source
        let original = fixture.plan
        await source.setStatus(.denied)

        if convert {
            await planner.convertToMVS(original)
        } else {
            await planner.reschedule(original, by: 1800)
        }

        #expect(try await planner.repository.fetchAll() == [original])
        #expect(planner.plans == [original])
        await source.setStatus(.authorized)

        if convert {
            await planner.convertToMVS(original)
        } else {
            await planner.reschedule(original, by: 1800)
        }

        let expectedStart = convert ? original.startDate : original.startDate + 1800
        let expectedDuration = convert ? 15 : 60
        let updated = try #require(planner.plans.first)
        let eventId = try #require(updated.calendarEventId)
        let event = await source.eventWindow(for: eventId)
        #expect(updated.startDate == expectedStart)
        #expect(updated.durationMinutes == expectedDuration)
        #expect(event?.startDate == expectedStart)
        #expect(event?.durationMinutes == expectedDuration)

        await planner.undo()
        #expect(try await planner.repository.fetchAll() == [original])
        let revertedEvent = await source.eventWindow(for: eventId)
        #expect(revertedEvent?.startDate == original.startDate)
        #expect(revertedEvent?.title == "Bio-Coach: Gym Session")
        #expect(revertedEvent?.durationMinutes == 60)
    }

    @Test("Failed deletion and failed undo both remain retryable")
    func retriesLinkedDeleteAndUndo() async throws {
        let fixture = try await linkedPlan()
        let planner = fixture.planner
        let source = fixture.source
        let original = fixture.plan
        await source.setStatus(.denied)
        await planner.delete(original)
        #expect(try await planner.repository.fetchAll() == [original])

        await source.setStatus(.authorized)
        await planner.delete(original)
        #expect(planner.plans.isEmpty)
        #expect(await source.ownedEventCount() == 0)

        await source.setStatus(.denied)
        await planner.undo()
        #expect(planner.plans.isEmpty)

        await source.setStatus(.authorized)
        await planner.undo()
        let restored = try #require(planner.plans.first)
        #expect(restored.id == original.id)
        #expect(restored.calendarEventId != nil)
        #expect(await source.ownedEventCount() == 1)
    }

    @Test("Failed local writes leave the calendar intact and allow retry", arguments: [false, true])
    func retriesLocalWrite(deleting: Bool) async throws {
        let store = FailingPlanStore()
        let fixture = try await linkedPlan(store: store)
        let planner = fixture.planner
        let source = fixture.source
        let original = fixture.plan
        let eventId = try #require(original.calendarEventId)
        let event = await source.eventWindow(for: eventId)

        await store.failNextWrite()
        if deleting {
            await planner.delete(original)
        } else {
            await planner.reschedule(original, by: 1800)
        }
        #expect(try await store.fetchAll() == [original])
        #expect(await source.eventWindow(for: eventId) == event)

        if deleting {
            await planner.delete(original)
            #expect(try await store.fetchAll().isEmpty)
            #expect(await source.ownedEventCount() == 0)
        } else {
            await planner.reschedule(original, by: 1800)
            #expect(try await store.fetchAll().first?.startDate == original.startDate + 1800)
            #expect(await source.eventWindow(for: eventId)?.startDate == original.startDate + 1800)
        }
    }

    @Test("A rejected restore removes the new event and keeps undo available")
    func cleansUpFailedRestore() async throws {
        let store = FailingPlanStore()
        let fixture = try await linkedPlan(store: store)
        let planner = fixture.planner
        let source = fixture.source
        let original = fixture.plan
        let eventId = try #require(original.calendarEventId)
        await planner.reschedule(original, by: 1800)
        let moved = try #require(planner.plans.first)
        await planner.delete(moved)

        await store.failNextWrite()
        await planner.undo()
        #expect(try await store.fetchAll().isEmpty)
        #expect(await source.ownedEventCount() == 0)

        await planner.undo()
        let restored = try #require(planner.plans.first)
        let restoredEventId = try #require(restored.calendarEventId)
        #expect(restoredEventId != eventId)
        #expect(restored.startDate == original.startDate + 1800)
        #expect(await source.ownedEventCount() == 1)

        await planner.undo()
        #expect(planner.plans.first?.calendarEventId == restoredEventId)
        #expect(await source.eventWindow(for: restoredEventId)?.startDate == original.startDate)
    }

    @Test("A failed compensation can be retried without replaying the calendar write")
    func repairsLocalRollback() async throws {
        let store = FailingPlanStore()
        let fixture = try await linkedPlan(store: store)
        let planner = fixture.planner
        let source = fixture.source
        let original = fixture.plan
        let eventId = try #require(original.calendarEventId)
        await source.setStatus(.denied)
        await store.failNextWrite(after: 1)
        await planner.reschedule(original, by: 1800)

        #expect(planner.needsRepair)
        #expect(await source.eventWindow(for: eventId)?.startDate == original.startDate)
        await planner.retryRepair()
        #expect(try await store.fetchAll() == [original])
        #expect(!planner.needsRepair)
        #expect(planner.undoHistory.isEmpty)
    }

    @Test("Repeated actions on a stale row cannot move or resurrect the plan")
    func rejectsStaleActions() async throws {
        let fixture = try await linkedPlan()
        let planner = fixture.planner
        let source = fixture.source
        let original = fixture.plan
        async let first: Void = planner.reschedule(original, by: 1800)
        async let second: Void = planner.reschedule(original, by: 1800)
        _ = await (first, second)
        await planner.delete(original)
        let moved = try #require(planner.plans.first)
        #expect(moved.startDate == original.startDate + 1800)
        await planner.delete(moved)
        await planner.convertToMVS(moved)
        #expect(planner.plans.isEmpty)
        #expect(await source.ownedEventCount() == 0)
    }

    @Test("Manual plans can be saved, changed, deleted, and restored while offline")
    func editsManualPlanOffline() async throws {
        let planner = CalendarPlanner(persists: false, startsOffline: true)
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        await planner.find(start: start, end: start + 7200, duration: 3600)
        await planner.save(activity: .gym)
        let plan = try #require(planner.plans.first)

        await planner.reschedule(plan, by: 1800)
        let moved = try #require(planner.plans.first)
        #expect(moved.startDate == plan.startDate + 1800)
        await planner.convertToMVS(moved)
        let mvs = try #require(planner.plans.first)
        #expect(mvs.activityKind == .minimumViableSession)
        await planner.delete(mvs)
        #expect(planner.plans.isEmpty)
        await planner.undo()
        #expect(planner.plans == [mvs])
        await planner.undo()
        #expect(planner.plans == [moved])
        await planner.undo()
        #expect(planner.plans == [plan])
    }

    @Test("A stale event link cannot update or delete a different plan's event")
    func protectsWrongOwner() async throws {
        let store = ActivityPlanRepository(file: nil)
        let fixture = try await linkedPlan(store: store)
        let eventId = try #require(fixture.plan.calendarEventId)
        let event = await fixture.source.eventWindow(for: eventId)
        let start = fixture.plan.startDate + 7200
        let wrongOwner = PlannedActivityBlock(
            activityKind: .gym,
            startDate: start,
            endDate: start + 3600,
            calendarEventId: eventId,
            targetCalendarId: fixture.plan.targetCalendarId
        )
        try await store.insert(wrongOwner)
        await fixture.planner.load()

        await fixture.planner.convertToMVS(wrongOwner)
        await fixture.planner.delete(wrongOwner)

        #expect(try await store.fetchAll() == [fixture.plan, wrongOwner])
        #expect(await fixture.source.eventWindow(for: eventId) == event)
    }

    @Test("A failed link write cleans up the exported event and retains the manual plan")
    func cleansUpFailedExport() async {
        let store = FailingPlanStore()
        let source = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "training", title: "Training")]
        )
        let planner = CalendarPlanner(repository: store, source: source)
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        await planner.connect()
        await planner.find(start: start, end: start + 7200, duration: 3600)
        await store.failNextWrite(after: 1)

        await planner.save(activity: .gym, exportToCalendar: true)

        #expect(planner.plans.count == 1)
        #expect(planner.plans.first?.calendarEventId == nil)
        #expect(await source.ownedEventCount() == 0)
    }

    private struct Fixture {
        let planner: CalendarPlanner
        let source: InMemoryCalendarDataSource
        let plan: PlannedActivityBlock
    }

    private func linkedPlan(store: any ActivityPlanStoring = ActivityPlanRepository(file: nil)) async throws
        -> Fixture
    {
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
        return Fixture(planner: planner, source: source, plan: linked)
    }
}

actor FailingPlanStore: ActivityPlanStoring {
    private let repository = ActivityPlanRepository(file: nil)
    private var writesUntilFailure: Int?

    func failNextWrite(after successfulWrites: Int = 0) {
        writesUntilFailure = successfulWrites
    }

    func fetchAll() async throws -> [PlannedActivityBlock] {
        try await repository.fetchAll()
    }

    func fetchChanges() async throws -> [ActivityPlanChange] {
        try await repository.fetchChanges()
    }

    func fetchMatches() async throws -> [ActivityMatch] {
        try await repository.fetchMatches()
    }

    func saveMatches(_ matches: [ActivityMatch]) async throws {
        try checkWrite()
        try await repository.saveMatches(matches)
    }

    func insert(_ plan: PlannedActivityBlock) async throws {
        try checkWrite()
        try await repository.insert(plan)
    }

    func delete(id: UUID) async throws {
        try checkWrite()
        try await repository.delete(id: id)
    }

    func apply(_ change: ActivityPlanChange) async throws -> ActivityPlanChange {
        try checkWrite()
        return try await repository.apply(change)
    }

    func rollbackUncommittedChange(_ change: ActivityPlanChange) async throws {
        try checkWrite()
        try await repository.rollbackUncommittedChange(change)
    }

    func undo(changeID: UUID, changedAt: Date, undoID: UUID) async throws -> ActivityPlanChange {
        try checkWrite()
        return try await repository.undo(changeID: changeID, changedAt: changedAt, undoID: undoID)
    }

    func undo(
        changeID: UUID,
        changedAt: Date,
        undoID: UUID,
        restoring plan: PlannedActivityBlock?
    ) async throws -> ActivityPlanChange {
        try checkWrite()
        return try await repository.undo(
            changeID: changeID,
            changedAt: changedAt,
            undoID: undoID,
            restoring: plan
        )
    }

    private func checkWrite() throws {
        guard let remaining = writesUntilFailure else { return }
        if remaining == 0 {
            writesUntilFailure = nil
            throw CocoaError(.fileWriteNoPermission)
        }
        writesUntilFailure = remaining - 1
    }
}
