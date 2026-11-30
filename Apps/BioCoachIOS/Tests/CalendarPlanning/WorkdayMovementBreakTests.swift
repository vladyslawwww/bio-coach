import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import Testing

// WHITEBOX: CalendarPlanner is app-internal; the test exercises its public calendar and repository seams.
@testable import BioCoachCalendarPlanning

@MainActor
@Suite("Workday movement breaks")
struct WorkdayMovementBreakTests {
    @Test("AC-1: Workday movement plans use the selected calendar and reconcile around new meetings")
    func schedulesDistinctLinkedMovementBreaksWithoutChangingMeetings() async throws {
        let fixture = await makeFixture()
        await fixture.planner.connect()
        fixture.planner.selected = ["training"]
        fixture.planner.targetCalendarId = "training"
        await fixture.planner.scheduleMovementBreaks(in: fixture.workHours)
        let initialPlans = try await assertReservedPlans(fixture)

        await reconcileNewMeeting(fixture)
        try await assertMovedPlans(fixture, from: initialPlans)
        await fixture.planner.scheduleMovementBreaks(in: fixture.workHours)
        #expect(try await fixture.repository.fetchAll().count == 2)
        #expect(await fixture.source.ownedEventCount() == 2)
    }

    private struct Fixture {
        let planner: CalendarPlanner
        let repository: ActivityPlanRepository
        let source: InMemoryCalendarDataSource
        let workHours: DateInterval
        let meeting: CalendarBusyWindow
    }

    private func makeFixture() async -> Fixture {
        let start = Date(timeIntervalSince1970: 1_760_000_000)
        let workHours = DateInterval(start: start, end: start + 8 * 3600)
        let meeting = CalendarBusyWindow(
            id: "work-meeting",
            calendarId: "training",
            title: "Work meeting",
            startDate: start,
            endDate: start + 3600
        )
        let repository = ActivityPlanRepository(file: nil)
        let source = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "training", title: "Training")],
            busyWindows: [meeting]
        )
        return Fixture(
            planner: CalendarPlanner(repository: repository, source: source),
            repository: repository,
            source: source,
            workHours: workHours,
            meeting: meeting
        )
    }

    private func assertReservedPlans(_ fixture: Fixture) async throws -> [PlannedActivityBlock] {
        let plans = try await fixture.repository.fetchAll()
        #expect(plans.map(\.activityKind).sorted { $0.rawValue < $1.rawValue } == [.standingBreak, .walk])
        #expect(plans
            .allSatisfy { $0.startDate >= fixture.workHours.start && $0.endDate <= fixture.workHours.end })
        #expect(plans.allSatisfy { $0.calendarEventId != nil && $0.targetCalendarId == "training" })
        #expect(await fixture.source.ownedEventCount() == 2)
        let meetings = try await fixture.source.fetchBusyWindows(
            calendarIds: ["training"],
            startDate: fixture.workHours.start,
            endDate: fixture.workHours.end
        )
        #expect(meetings == [fixture.meeting])
        return plans
    }

    private func reconcileNewMeeting(_ fixture: Fixture) async {
        let meeting = CalendarBusyWindow(
            id: "new-meeting",
            calendarId: "training",
            title: "New meeting",
            startDate: fixture.workHours.start + 3900,
            endDate: fixture.workHours.start + 6600
        )
        await fixture.source.setBusyWindows([fixture.meeting, meeting])
        await fixture.planner.connect(availability: fixture.workHours)
    }

    private func assertMovedPlans(
        _ fixture: Fixture,
        from initialPlans: [PlannedActivityBlock]
    ) async throws {
        let plans = try await fixture.repository.fetchAll()
        let initialStarts = Dictionary(uniqueKeysWithValues: initialPlans.map { ($0.id, $0.startDate) })
        #expect(plans.allSatisfy { initialStarts[$0.id] != $0.startDate })
        #expect(Set(plans.compactMap(\.calendarEventId)) == Set(initialPlans.compactMap(\.calendarEventId)))
        #expect(await fixture.source.ownedEventCount() == 2)
        let meetings = try await fixture.source.fetchBusyWindows(
            calendarIds: ["training"],
            startDate: fixture.workHours.start,
            endDate: fixture.workHours.end
        )
        #expect(meetings.count == 2)
        #expect(meetings.contains(fixture.meeting))
        #expect(meetings.contains(where: { $0.id == "new-meeting" }))
    }
}
