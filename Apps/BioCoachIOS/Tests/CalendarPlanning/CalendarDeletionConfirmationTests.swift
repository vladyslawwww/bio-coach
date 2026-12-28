import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import Testing

// WHITEBOX: The planner is internal to the application; tests exercise its public calendar seams.
@testable import BioCoachCalendarPlanning

@MainActor
@Suite("Calendar deletion confirmation")
struct CalendarDeletionConfirmationTests {
    @Test("AC-1: A stale identifier is recovered through its ownership marker")
    func staleIdentifierUsesOwnershipMarker() async throws {
        let fixture = try await linkedPlan()
        let eventId = try #require(fixture.plan.calendarEventId)
        let staleLink = fixture.plan.withCalendarLink(eventId: "unresolved-event", calendarId: "training")
        try await fixture.planner.repository.insert(staleLink)

        await fixture.planner.connect()

        #expect(try await fixture.planner.repository.fetchChanges().isEmpty)
        #expect(try await fixture.planner.repository.fetchAll().first?.calendarEventId == eventId)
        #expect(fixture.planner.pendingDeletionConfirmation == nil)
    }

    @Test("AC-1: An unresolved accessible link asks before recording a skip")
    func unresolvedAccessibleCalendarRequiresConfirmation() async throws {
        let fixture = try await linkedPlan()
        let eventId = try #require(fixture.plan.calendarEventId)
        await fixture.source.makeOwnedEventUnresolvable(eventId: eventId)

        await fixture.planner.connect()

        #expect(fixture.planner.message.contains("Did you delete this workout from Calendar?"))
        #expect(fixture.planner.pendingDeletionConfirmation == fixture.plan)
        #expect(try await fixture.planner.repository.fetchChanges().isEmpty)
        #expect(try await fixture.planner.repository.fetchAll().first?.calendarEventId == eventId)

        let pending = try #require(fixture.planner.pendingDeletionConfirmation)
        await fixture.planner.confirmExternalDeletion(pending)

        let changes = try await fixture.planner.repository.fetchChanges()
        #expect(changes.count == 1)
        #expect(changes.first?.reason.contains("deleted from Calendar") == true)
        #expect(try await fixture.planner.repository.fetchAll().first?.calendarEventId == nil)
        #expect(fixture.planner.pendingDeletionConfirmation == nil)
        #expect(await fixture.source.ownedEventCount() == 0)
    }

    @Test("AC-1: A workout found again at confirmation is relinked without a skip")
    func eventReappearingBeforeConfirmationIsRelinked() async throws {
        let fixture = try await linkedPlan()
        let originalEventId = try #require(fixture.plan.calendarEventId)
        await fixture.source.makeOwnedEventUnresolvable(eventId: originalEventId)
        await fixture.planner.connect()
        let pending = try #require(fixture.planner.pendingDeletionConfirmation)
        await fixture.source.setCalendars([
            CalendarSourceInfo(id: "training", title: "Training"),
            CalendarSourceInfo(id: "other", title: "Other"),
        ])
        let replacementEventId = try await fixture.source.saveOwnedEvent(
            for: fixture.plan,
            inCalendarId: "other"
        )

        await fixture.planner.confirmExternalDeletion(pending)

        let refreshed = try #require(try await fixture.planner.repository.fetchAll().first)
        #expect(refreshed.calendarEventId == replacementEventId)
        #expect(refreshed.targetCalendarId == "other")
        #expect(try await fixture.planner.repository.fetchChanges().isEmpty)
        #expect(fixture.planner.pendingDeletionConfirmation == nil)
    }

    @Test("AC-1: Revocation after the prompt cannot record a skip")
    func revokedAccessAtConfirmationKeepsPlanAndHistory() async throws {
        let fixture = try await linkedPlan()
        let eventId = try #require(fixture.plan.calendarEventId)
        await fixture.source.makeOwnedEventUnresolvable(eventId: eventId)
        await fixture.planner.connect()
        let pending = try #require(fixture.planner.pendingDeletionConfirmation)
        await fixture.source.setStatus(.denied)

        await fixture.planner.confirmExternalDeletion(pending)

        #expect(try await fixture.planner.repository.fetchChanges().isEmpty)
        #expect(try await fixture.planner.repository.fetchAll().first?.calendarEventId == eventId)
        #expect(fixture.planner.pendingDeletionConfirmation == nil)
    }

    @Test("AC-1: A read failure after the prompt cannot record a skip")
    func failedReadAtConfirmationKeepsPlanAndHistory() async throws {
        let fixture = try await linkedPlan()
        let eventId = try #require(fixture.plan.calendarEventId)
        await fixture.source.makeOwnedEventUnresolvable(eventId: eventId)
        await fixture.planner.connect()
        let pending = try #require(fixture.planner.pendingDeletionConfirmation)
        await fixture.source.setEventFetchShouldThrowError(true)

        await fixture.planner.confirmExternalDeletion(pending)

        #expect(try await fixture.planner.repository.fetchChanges().isEmpty)
        #expect(try await fixture.planner.repository.fetchAll().first?.calendarEventId == eventId)
        #expect(fixture.planner.pendingDeletionConfirmation == nil)
    }

    @Test("AC-1: An inaccessible calendar does not prompt or record a skip")
    func inaccessibleCalendarDoesNotPrompt() async throws {
        let fixture = try await linkedPlan()
        let eventId = try #require(fixture.plan.calendarEventId)
        await fixture.source.makeOwnedEventUnresolvable(eventId: eventId)
        await fixture.source.setCalendars([])

        await fixture.planner.connect()

        #expect(fixture.planner.pendingDeletionConfirmation == nil)
        #expect(try await fixture.planner.repository.fetchChanges().isEmpty)
        #expect(try await fixture.planner.repository.fetchAll().first?.calendarEventId == eventId)
    }

    @Test("AC-1: Marker search follows a workout moved to another accessible calendar")
    func markerSearchFollowsCalendarMove() async throws {
        let fixture = try await linkedPlan()
        let originalEventId = try #require(fixture.plan.calendarEventId)
        await fixture.source.setCalendars([
            CalendarSourceInfo(id: "training", title: "Training"),
            CalendarSourceInfo(id: "other", title: "Other"),
        ])
        let movedEventId = try #require(await fixture.source.moveOwnedEventToCalendarExternally(
            eventId: originalEventId,
            calendarId: "other"
        ))

        await fixture.planner.connect()

        let refreshed = try #require(try await fixture.planner.repository.fetchAll().first)
        #expect(refreshed.calendarEventId == movedEventId)
        #expect(refreshed.targetCalendarId == "other")
        #expect(fixture.planner.pendingDeletionConfirmation == nil)
        #expect(try await fixture.planner.repository.fetchChanges().isEmpty)
        #expect(await fixture.source.ownedEventCount() == 1)
    }

    private struct Fixture {
        let planner: CalendarPlanner
        let source: InMemoryCalendarDataSource
        let plan: PlannedActivityBlock
    }

    private func linkedPlan() async throws -> Fixture {
        let source = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "training", title: "Training")]
        )
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        let plan = PlannedActivityBlock(activityKind: .gym, startDate: start, endDate: start + 3600)
        let eventId = try await source.saveOwnedEvent(for: plan, inCalendarId: "training")
        let linked = plan.withCalendarLink(eventId: eventId, calendarId: "training")
        let repository = ActivityPlanRepository(file: nil)
        try await repository.insert(linked)
        let planner = CalendarPlanner(repository: repository, source: source)
        await planner.load()
        planner.selected = ["training"]
        return Fixture(planner: planner, source: source, plan: linked)
    }
}
