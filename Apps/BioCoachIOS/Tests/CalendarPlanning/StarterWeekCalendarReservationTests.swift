import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import Testing

// WHITEBOX: The planner is internal to the application. Tests exercise its screen actions.
@testable import BioCoachCalendarPlanning

@MainActor
@Suite("AC-1 starter-week calendar reservations")
struct StarterWeekCalendarReservationTests {
    @Test("Reservations survive resume and retry without duplicate events")
    func resumesWithoutDuplicatingReservations() async throws {
        let start = Date(timeIntervalSince1970: 1_764_518_400)
        let week = makeWeek(start: start, dayOffsets: [1, 3])
        let fixture = await reservationFixture(for: week)
        fixture.planner.targetCalendarId = "training"
        await fixture.planner.reserveStarterWeek(week, in: "training", now: start)
        let originalIDs = try await Set(fixture.store.fetchAll().compactMap(\.calendarEventId))
        #expect(originalIDs.count == 2)

        let resumed = CalendarPlanner(
            repository: fixture.store,
            source: fixture.source,
            starterWeek: week
        )
        await resumed.load()
        await resumed.connect()

        let savedPlans = try await fixture.store.fetchAll()
        #expect(resumed.targetCalendarId == "training")
        #expect(savedPlans.count == 2)
        #expect(Set(savedPlans.compactMap(\.calendarEventId)) == originalIDs)
        #expect(await fixture.source.ownedEventCount() == 2)
    }

    @Test("Available entries retry after a busy day without replacing completed reservations")
    func retriesOnlyUnavailableStarterEntries() async throws {
        let start = Date(timeIntervalSince1970: 1_764_518_400)
        let week = makeWeek(start: start, dayOffsets: [1, 3])
        let fixture = await reservationFixture(for: week)
        let calendar = Calendar.current
        let blockedDay = calendar.date(byAdding: .day, value: 3, to: start) ?? start
        let blockedStart = calendar.startOfDay(for: blockedDay)
        await fixture.source.setBusyWindows([CalendarBusyWindow(
            id: "blocked-starter-session",
            calendarId: "training",
            startDate: blockedStart,
            endDate: blockedStart.addingTimeInterval(86400),
            isAllDay: true
        )])
        fixture.planner.targetCalendarId = "training"
        await fixture.planner.reserveStarterWeek(week, in: "training", now: start)
        let initialIDs = try await Set(fixture.store.fetchAll().compactMap(\.calendarEventId))
        #expect(initialIDs.count == 1)
        #expect(fixture.planner.message.contains("1 scheduled day had no available time"))

        await fixture.source.setBusyWindows([])
        await fixture.planner.reserveStarterWeek(week, in: "training", now: start)
        let retriedIDs = try await Set(fixture.store.fetchAll().compactMap(\.calendarEventId))
        #expect(retriedIDs.count == 2)
        #expect(initialIDs.isSubset(of: retriedIDs))
        #expect(await fixture.source.ownedEventCount() == 2)
    }

    @Test("Undo removes only reservations created for this starter week")
    func undoIsScopedToThisWeek() async throws {
        let start = Date(timeIntervalSince1970: 1_764_518_400)
        let week = makeWeek(start: start, dayOffsets: [1])
        let fixture = await reservationFixture(for: week)
        let manualStart = start.addingTimeInterval(14 * 86400)
        let manualPlan = PlannedActivityBlock(
            activityKind: .gym,
            startDate: manualStart,
            endDate: manualStart.addingTimeInterval(3600),
            targetCalendarId: "training"
        )
        let manualEventID = try await fixture.source.saveOwnedEvent(for: manualPlan, inCalendarId: "training")
        let linkedManual = manualPlan.withCalendarLink(eventId: manualEventID, calendarId: "training")
        try await fixture.store.insert(linkedManual)

        await fixture.planner.reserveStarterWeek(week, in: "training", now: start)
        await fixture.planner.undoStarterWeek(week)

        #expect(try await fixture.store.fetchAll() == [linkedManual])
        #expect(await fixture.source.ownedEventCount() == 1)
        #expect(await fixture.source.eventWindow(for: manualEventID) != nil)
    }

    @Test("Calendar denial leaves manual planning usable")
    func deniedCalendarKeepsManualPlanningUsable() async throws {
        let start = Date(timeIntervalSince1970: 1_764_518_400)
        let week = makeWeek(start: start, dayOffsets: [1])
        let fixture = await reservationFixture(for: week, status: .denied)

        #expect(fixture.planner.message.contains("manually"))
        await fixture.planner.find(start: start, end: start.addingTimeInterval(7200), duration: 3600)
        await fixture.planner.save(activity: .gym)

        #expect(fixture.planner.calendars.isEmpty)
        #expect(try await fixture.store.fetchAll().count == 1)
        #expect(await fixture.source.ownedEventCount() == 0)
    }

    @Test("New starter weeks keep separate reservation and undo identities")
    func reservationIdentityIsScopedToWeek() async throws {
        let start = Date(timeIntervalSince1970: 1_764_518_400)
        let session = StarterWeekSession(
            id: 0,
            dayLabel: "Monday",
            focus: "Full body",
            exerciseName: "Leg Press",
            target: TrainingSetTarget(loadKg: nil, reps: 8, sets: 2)
        )
        let firstWeek = StarterWeek(
            reservationID: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)),
            sessions: [session]
        )
        let secondWeek = StarterWeek(
            reservationID: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2)),
            sessions: [session]
        )
        let fixture = await reservationFixture(for: firstWeek)
        await fixture.planner.reserveStarterWeek(firstWeek, in: "training", now: start)
        await fixture.planner.reserveStarterWeek(
            secondWeek,
            in: "training",
            now: start.addingTimeInterval(7 * 86400)
        )

        #expect(try await fixture.store.fetchAll().count == 2)
        await fixture.planner.undoStarterWeek(firstWeek)
        let remaining = try await fixture.store.fetchAll()
        #expect(remaining.count == 1)
        #expect(remaining.first?.reservationKey?.contains(secondWeek.reservationID?.uuidString ?? "") == true)
        #expect(await fixture.source.ownedEventCount() == 1)
    }

    private struct Fixture {
        let store: ActivityPlanRepository
        let source: InMemoryCalendarDataSource
        let planner: CalendarPlanner
    }

    private func reservationFixture(
        for week: StarterWeek,
        status: CalendarPermissionStatus = .authorized
    ) async -> Fixture {
        let store = ActivityPlanRepository(file: nil)
        let source = InMemoryCalendarDataSource(
            status: status,
            calendars: [CalendarSourceInfo(id: "training", title: "Training")]
        )
        let planner = CalendarPlanner(repository: store, source: source, starterWeek: week)
        await planner.connect()
        return Fixture(store: store, source: source, planner: planner)
    }

    private func makeWeek(start: Date, dayOffsets: [Int]) -> StarterWeek {
        let calendar = Calendar.current
        let exercises = ["Leg Press", "Seated Row", "Goblet Squat", "Dumbbell Row"]
        let sessions = dayOffsets.enumerated().map { index, dayOffset in
            let day = calendar.date(byAdding: .day, value: dayOffset, to: start) ?? start
            return StarterWeekSession(
                id: index,
                dayLabel: weekdayLabel(day, calendar: calendar),
                focus: "Full body",
                exerciseName: exercises[index % exercises.count],
                target: TrainingSetTarget(loadKg: nil, reps: 8, sets: 2)
            )
        }
        return StarterWeek(sessions: sessions)
    }

    private func weekdayLabel(_ date: Date, calendar: Calendar) -> String {
        let labels = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
        return labels[calendar.component(.weekday, from: date) - 1]
    }
}
