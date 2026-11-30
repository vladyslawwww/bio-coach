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
