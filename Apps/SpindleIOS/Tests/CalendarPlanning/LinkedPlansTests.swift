import Foundation
import SpindleDomain
import SpindlePersistence
import SpindleSync
import Testing

// WHITEBOX: LinkedPlans is app-internal; the tests use its real repository and the calendar double.
@testable import SpindleCalendarPlanning

@MainActor
@Suite("Plans linked to calendar events")
struct LinkedPlansTests {
    private let now = Date(timeIntervalSince1970: 1_760_000_000)
    private let repository = ActivityPlanRepository(file: nil)
    private let calendar = InMemoryCalendarDataSource(calendars: [
        CalendarSourceInfo(id: "holidays", title: "Holidays", allowsContentModifications: false),
        CalendarSourceInfo(id: "training", title: "Training"),
        CalendarSourceInfo(id: "home", title: "Home"),
    ])

    private var linked: LinkedPlans {
        LinkedPlans(plans: repository, calendar: calendar)
    }

    private func hours(_ value: Double) -> Date {
        now + value * 3600
    }

    private func block(_ kind: PlannedActivityKind, _ start: Double, _ end: Double) -> PlannedActivityBlock {
        PlannedActivityBlock(
            activityKind: kind,
            startDate: hours(start),
            endDate: hours(end),
            customTitle: "Upper A",
            notes: "Bring straps"
        )
    }

    private func eventStart(_ plan: PlannedActivityBlock) async throws -> Date? {
        try await calendar.eventWindow(for: #require(plan.calendarEventId))?.startDate
    }

    @Test("A new plan goes into the first calendar Spindle may write to")
    func adds() async throws {
        let plan = try await linked.add(block(.gym, 1, 2))
        #expect(plan.targetCalendarId == "training")
        #expect(try await eventStart(plan) == hours(1))
        #expect(try await repository.fetchAll() == [plan])
    }

    @Test("A plan is saved without an event when calendar access is off")
    func addsWithoutCalendar() async throws {
        await calendar.setStatus(.denied)
        let plan = try await linked.add(block(.gym, 1, 2))
        #expect(plan.calendarEventId == nil)
        #expect(try await repository.fetchAll() == [plan])
    }

    @Test("A calendar failure leaves no half-saved plan")
    func addRollsBack() async throws {
        await calendar.setShouldThrowError(true)
        await #expect(throws: CalendarSyncError.self) { try await linked.add(block(.gym, 1, 2)) }
        #expect(try await repository.fetchAll().isEmpty)
    }

    @Test("Moving and restoring a plan moves its event both ways")
    func replacesAndRestores() async throws {
        let plan = try await linked.add(block(.gym, 1, 2))
        let moved = plan.scheduled(from: hours(3), to: hours(4))
        try await linked.replace([plan], with: [moved])
        #expect(try await eventStart(plan) == hours(3))

        try await linked.restore([plan])
        #expect(try await eventStart(plan) == hours(1))
        #expect(try await repository.fetchAll() == [plan])
    }

    @Test("A failed calendar change keeps the previous plan")
    func replaceAndRemoveRollBack() async throws {
        let plan = try await linked.add(block(.gym, 1, 2))
        await calendar.setShouldThrowError(true)
        await #expect(throws: CalendarSyncError.self) {
            try await linked.replace([plan], with: [plan.scheduled(from: hours(3), to: hours(4))])
        }
        await #expect(throws: CalendarSyncError.self) { try await linked.remove(id: plan.id) }
        #expect(try await repository.fetchAll() == [plan])
    }

    @Test("Removing deletes the event, and restoring makes a new one")
    func removesAndRestores() async throws {
        let plan = try await linked.add(block(.gym, 1, 2))
        #expect(try await linked.remove(id: plan.id) == plan)
        #expect(await calendar.ownedEventCount() == 0)
        #expect(try await linked.remove(id: plan.id) == nil)

        try await linked.restore([plan])
        let restored = try #require(try await repository.fetchAll().first)
        #expect(try await eventStart(restored) == hours(1))
    }

    @Test("AC-2: a workout moved in the calendar app moves in Spindle and keeps its details")
    func followsMoves() async throws {
        let plan = try await linked.add(block(.gym, 1, 2))
        let eventId = try #require(plan.calendarEventId)
        await calendar.moveOwnedEventExternally(eventId: eventId, startDate: hours(5), endDate: hours(6.5))

        try await linked.followCalendarChanges(now: now)

        #expect(try await repository.fetchAll() == [plan.scheduled(from: hours(5), to: hours(6.5))])
    }

    @Test("AC-2: a workout deleted in the calendar app leaves the plan, unless it is already over")
    func followsDeletions() async throws {
        let past = try await linked.add(block(.gym, -2, -1))
        let plan = try await linked.add(block(.gym, 1, 2))
        for deleted in [past, plan] {
            try await calendar.deleteOwnedEventExternally(eventId: #require(deleted.calendarEventId))
        }

        try await linked.followCalendarChanges(now: now)

        #expect(try await repository.fetchAll() == [past])
    }

    @Test("AC-2: workouts swapped in the calendar app are both followed, and may overlap")
    func followsSwaps() async throws {
        let first = try await linked.add(block(.gym, 1, 2))
        let second = try await linked.add(block(.walk, 3, 4))
        for (plan, start) in [(first, 3.5), (second, 1)] {
            try await calendar.moveOwnedEventExternally(
                eventId: #require(plan.calendarEventId), startDate: hours(start), endDate: hours(start + 3)
            )
        }

        try await linked.followCalendarChanges(now: now)

        #expect(try await repository.fetchAll() == [
            second.scheduled(from: hours(1), to: hours(4)), first.scheduled(from: hours(3.5), to: hours(6.5)),
        ])
    }

    @Test("A plan whose event the user deleted can still be removed or moved")
    func changesPlansWithoutEvents() async throws {
        let walk = try await linked.add(block(.walk, 1, 2))
        let gym = try await linked.add(block(.gym, 3, 4))
        for plan in [walk, gym] {
            try await calendar.deleteOwnedEventExternally(eventId: #require(plan.calendarEventId))
        }

        #expect(try await linked.remove(id: walk.id) == walk)
        try await linked.replace([gym], with: [gym.scheduled(from: hours(5), to: hours(6))])

        let moved = try #require(try await repository.fetchAll().first)
        #expect(try await eventStart(moved) == hours(5))
        #expect(await calendar.ownedEventCount() == 1)
    }

    @Test("A plan whose calendar is gone, or cannot be read, is kept")
    func keepsUnresolvedPlans() async throws {
        let plan = try await linked.add(block(.gym, 1, 2))
        try await calendar.deleteOwnedEventExternally(eventId: #require(plan.calendarEventId))
        await calendar.setCalendars([])
        try await linked.followCalendarChanges(now: now)
        await calendar.setStatus(.denied)
        try await linked.followCalendarChanges(now: now)
        #expect(try await repository.fetchAll() == [plan])
    }

    @Test("AC-2: movement breaks avoid meetings and other plans but ignore all-day events")
    func addsMovementBreaks() async throws {
        await calendar.setBusyWindows([
            busy("meeting", 0, 2), busy("birthday", 0, 24, allDay: true),
        ])
        let gym = try await linked.add(block(.gym, 2, 3))

        let breaks = try await linked.addMovementBreaks(
            in: DateInterval(start: now, end: hours(8)), now: now
        )

        #expect(breaks.map(\.activityKind) == [.walk, .standingBreak])
        #expect(breaks.map(\.durationMinutes) == [15, 5])
        #expect(breaks.allSatisfy { $0.startDate >= gym.endDate && $0.calendarEventId != nil })
        #expect(try await repository.fetchAll().count == 3)
    }

    @Test("A full day books nothing")
    func noRoomForBreaks() async throws {
        await calendar.setBusyWindows([busy("meeting", 0, 8)])
        await #expect(throws: LinkedPlans.PlanError.self) {
            try await linked.addMovementBreaks(in: DateInterval(start: now, end: hours(8)), now: now)
        }
        #expect(try await repository.fetchAll().isEmpty)
    }

    @Test("AC-2: protecting the wind-down moves a walk and its event, and can be undone")
    func protectsWindDown() async throws {
        await calendar.setBusyWindows([busy("meeting", 0, 3)])
        let walk = try await linked.add(block(.walk, 6, 6.5))
        let gym = try await linked.add(block(.gym, 6.5, 7))

        let previous = try await linked.protectWindDown(
            DateInterval(start: hours(6), end: hours(7)), now: now
        )

        #expect(previous == [walk])
        #expect(try await eventStart(walk) == hours(3))
        #expect(try await eventStart(gym) == hours(6.5))

        try await linked.restore([walk])
        #expect(try await repository.fetchAll() == [walk, gym])
    }

    @Test("AC-2: undoing a wind-down puts back plans whose old and new times cross")
    func undoesCrossingMoves() async throws {
        await calendar.setBusyWindows([busy("meeting", 0, 4.5)])
        let walk = try await linked.add(block(.walk, 5, 6.25))
        let stretch = try await linked.add(block(.standingBreak, 6.25, 6.5))

        let previous = try await linked.protectWindDown(
            DateInterval(start: hours(6), end: hours(7)), now: now
        )
        #expect(try await eventStart(walk) == hours(4.5))
        #expect(try await eventStart(stretch) == hours(5.75))

        try await linked.restore(previous)
        #expect(try await repository.fetchAll() == [walk, stretch])
        #expect(try await eventStart(stretch) == hours(6.25))
    }

    @Test("A wind-down that cannot be cleared changes nothing")
    func noRoomBeforeWindDown() async throws {
        await calendar.setBusyWindows([busy("meeting", 0, 6)])
        let walk = try await linked.add(block(.walk, 6, 6.5))
        await #expect(throws: LinkedPlans.PlanError.self) {
            try await linked.protectWindDown(DateInterval(start: hours(6), end: hours(7)), now: now)
        }
        #expect(try await repository.fetchAll() == [walk])
    }

    private func busy(_ id: String, _ start: Double, _ end: Double, allDay: Bool = false)
        -> CalendarBusyWindow
    {
        CalendarBusyWindow(
            id: id, calendarId: "home", startDate: hours(start), endDate: hours(end), isAllDay: allDay
        )
    }
}
