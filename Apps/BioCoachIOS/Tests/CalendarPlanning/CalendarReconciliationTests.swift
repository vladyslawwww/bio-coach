import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import Testing

// WHITEBOX: The planner is internal to the application. Tests exercise calendar refresh behavior.
@testable import BioCoachCalendarPlanning

@MainActor
@Suite("Calendar reconciliation")
struct CalendarReconciliationTests {
    @Test("AC-1: A confirmed external deletion records one durable skip without recreating the event")
    func recordsConfirmedDeletionOnceAndKeepsRecoveryPlanLocal() async throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "calendar-skip-\(UUID().uuidString).json")
        defer {
            do { try FileManager.default.removeItem(at: file) } catch { Issue.record(error) }
        }
        let repository = ActivityPlanRepository(file: file)
        let fixture = try await linkedPlan(repository: repository)
        let eventId = try #require(fixture.plan.calendarEventId)
        await fixture.source.externallyDeleteOwnedEvent(eventId: eventId, planID: fixture.plan.id)

        await fixture.planner.connect()
        let skippedChanges = try await ActivityPlanRepository(file: file).fetchChanges().filter {
            $0.reason.contains("deleted from Calendar")
        }
        #expect(skippedChanges.count == 1)
        let detached = try #require(try await fixture.planner.repository.fetchAll().first)
        #expect(detached.id == fixture.plan.id)
        #expect(detached.calendarEventId == nil)
        #expect(await fixture.source.ownedEventCount() == 0)

        let availabilityStart = Date(timeIntervalSince1970: 3_000_000_000)
        let availability = DateInterval(start: availabilityStart, end: availabilityStart + 172_800)
        let alternatives = fixture.planner.recoveryAlternatives(
            for: detached,
            availability: availability,
            workouts: []
        )
        let later = try #require(alternatives.first(where: { $0.kind == .later }))
        await fixture.planner.applyRecovery(detached, alternative: later)
        let replanned = try #require(try await ActivityPlanRepository(file: file).fetchAll().first)
        #expect(replanned.startDate == later.startDate)
        #expect(replanned.calendarEventId == nil)

        let reopenedPlanner = CalendarPlanner(
            repository: ActivityPlanRepository(file: file),
            source: fixture.source
        )
        await reopenedPlanner.load()
        #expect(reopenedPlanner.skippedPlanIDs.contains(fixture.plan.id))
        #expect(reopenedPlanner.overlapReasons[fixture.plan.id]?.contains("Skipped") == true)

        await fixture.planner.connect()
        let retriedChanges = try await ActivityPlanRepository(file: file).fetchChanges().filter {
            $0.reason.contains("deleted from Calendar")
        }
        #expect(retriedChanges.count == 1)
        #expect(await fixture.source.ownedEventCount() == 0)
    }

    @Test("AC-1: Permission loss does not convert missing visibility into a skip")
    func revokedPermissionDoesNotRecordSkip() async throws {
        let fixture = try await linkedPlan()
        let eventId = try #require(fixture.plan.calendarEventId)
        await fixture.source.externallyDeleteOwnedEvent(eventId: eventId, planID: fixture.plan.id)
        await fixture.source.setStatus(.denied)

        await fixture.planner.connect()

        #expect(try await fixture.planner.repository.fetchChanges().isEmpty)
        #expect(try await fixture.planner.repository.fetchAll().first?.calendarEventId == eventId)
    }

    @Test("AC-1: A failed linked-event read leaves the plan and skip history unchanged")
    func failedLinkedEventReadDoesNotRecordSkip() async throws {
        let fixture = try await linkedPlan()
        let eventId = try #require(fixture.plan.calendarEventId)
        await fixture.source.externallyDeleteOwnedEvent(eventId: eventId, planID: fixture.plan.id)
        await fixture.source.setEventFetchShouldThrowError(true)

        await fixture.planner.connect()

        #expect(try await fixture.planner.repository.fetchChanges().isEmpty)
        #expect(try await fixture.planner.repository.fetchAll().first?.calendarEventId == eventId)
    }

    @Test("AC-1: An unresolved linked-event identifier is ambiguous and is not a skip")
    func ambiguousLinkedEventVisibilityDoesNotRecordSkip() async throws {
        let fixture = try await linkedPlan()
        let ambiguous = fixture.plan.withCalendarLink(eventId: "unresolved-event", calendarId: "training")
        try await fixture.planner.repository.insert(ambiguous)

        await fixture.planner.connect()

        #expect(try await fixture.planner.repository.fetchChanges().isEmpty)
        #expect(try await fixture.planner.repository.fetchAll().first?.calendarEventId == "unresolved-event")
    }

    @Test("AC-1: Coach removal does not record an external-deletion skip")
    func coachRemovalDoesNotRecordSkip() async throws {
        let fixture = try await linkedPlan()

        await fixture.planner.delete(fixture.plan)
        await fixture.planner.undo()
        await fixture.planner.connect()

        #expect(try await fixture.planner.repository.fetchAll().first?.calendarEventId != nil)
        #expect(try await fixture.planner.repository.fetchChanges().isEmpty)
        #expect(await fixture.source.ownedEventCount() == 1)
    }

    @Test("AC-1: External moves persist and a later meeting updates the owned event in place")
    func reconcilesExternalMoveAndAdditionalMeeting() async throws {
        let fixture = try await linkedPlan()
        let first = try await preserveExternalMove(fixture)
        let replanned = try await addMeetingAndReconcile(fixture, first: first)
        await fixture.planner.connect(availability: first.availability)
        #expect(await fixture.source.ownedEventCount() == 1)
        #expect(try await fixture.planner.repository.fetchAll().first?.startDate == replanned.startDate)
    }

    @Test("An overlapping moved workout offers an alternative that updates its existing event")
    func appliesOfferedAlternative() async throws {
        let fixture = try await linkedPlan()
        let first = try await preserveExternalMove(fixture)
        let movedPlan = try #require(fixture.planner.plans.first)
        await fixture.planner.findAlternative(for: movedPlan, in: first.availability)
        let updated = try #require(try await fixture.planner.repository.fetchAll().first)
        let eventId = try #require(fixture.plan.calendarEventId)
        #expect(updated.startDate != first.movedStart)
        #expect(updated.calendarEventId == eventId)
        #expect(await fixture.source.eventWindow(for: eventId)?.startDate == updated.startDate)
        #expect(await fixture.source.ownedEventCount() == 1)
        #expect(fixture.planner.overlapReasons[fixture.plan.id]?.contains("selected window") == true)
    }

    private struct Fixture {
        let planner: CalendarPlanner
        let source: InMemoryCalendarDataSource
        let plan: PlannedActivityBlock
    }

    private struct FirstSync {
        let availability: DateInterval
        let movedStart: Date
        let meeting: CalendarBusyWindow
    }

    private func linkedPlan(repository: ActivityPlanRepository =
        ActivityPlanRepository(file: nil)) async throws -> Fixture
    {
        let source = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "training", title: "Training")]
        )
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        let plan = PlannedActivityBlock(activityKind: .gym, startDate: start, endDate: start + 3600)
        let eventId = try await source.saveOwnedEvent(for: plan, inCalendarId: "training")
        let linked = plan.withCalendarLink(eventId: eventId, calendarId: "training")
        try await repository.insert(linked)
        let planner = CalendarPlanner(repository: repository, source: source)
        await planner.load()
        planner.selected = ["training"]
        return Fixture(planner: planner, source: source, plan: linked)
    }

    private func preserveExternalMove(_ fixture: Fixture) async throws -> FirstSync {
        let eventId = try #require(fixture.plan.calendarEventId)
        let movedStart = fixture.plan.startDate + 18000
        let availability = DateInterval(start: movedStart - 10800, end: movedStart + 10800)
        let meeting = CalendarBusyWindow(
            id: "meeting-one",
            calendarId: "training",
            startDate: movedStart,
            endDate: movedStart + 3600
        )
        await fixture.source.moveOwnedEventExternally(
            eventId: eventId,
            startDate: movedStart,
            endDate: movedStart + 3600
        )
        await fixture.source.setBusyWindows([meeting])
        await fixture.planner.connect(availability: availability)
        let saved = try #require(try await fixture.planner.repository.fetchAll().first)
        #expect(saved.startDate == movedStart)
        #expect(fixture.planner.overlappingPlanIDs.contains(fixture.plan.id))
        #expect(fixture.planner.overlapReasons[fixture.plan.id]?.contains("preserved") == true)
        #expect(await fixture.source.ownedEventCount() == 1)
        return FirstSync(availability: availability, movedStart: movedStart, meeting: meeting)
    }

    private func addMeetingAndReconcile(
        _ fixture: Fixture,
        first: FirstSync
    ) async throws -> PlannedActivityBlock {
        let eventId = try #require(fixture.plan.calendarEventId)
        let secondMeeting = CalendarBusyWindow(
            id: "meeting-two",
            calendarId: "training",
            startDate: first.movedStart + 1800,
            endDate: first.movedStart + 5400
        )
        await fixture.source.setBusyWindows([first.meeting, secondMeeting])
        await fixture.planner.connect(availability: first.availability)
        let replanned = try #require(try await fixture.planner.repository.fetchAll().first)
        #expect(replanned.startDate != first.movedStart)
        #expect(replanned.startDate >= first.availability.start)
        #expect(replanned.endDate <= first.availability.end)
        #expect(replanned.calendarEventId == eventId)
        #expect(await fixture.source.eventWindow(for: eventId)?.startDate == replanned.startDate)
        #expect(fixture.planner.message.contains("new calendar event conflicts"))
        let preservedMeetings = try await fixture.source.fetchBusyWindows(
            calendarIds: ["training"],
            startDate: first.availability.start,
            endDate: first.availability.end
        )
        #expect(preservedMeetings == [first.meeting, secondMeeting])
        return replanned
    }
}
