import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import Testing

// WHITEBOX: Exercises CalendarPlanner.protectWindDown with selected calendars, future bounds, and undo.
@testable import BioCoachCalendarPlanning

@MainActor
@Suite("Sleep wind-down calendar integration")
struct SleepWindDownIntegrationTests {
    @Test("AC-1 (#57): protectWindDown avoids selected meetings, skips past free slot, preserves workout")
    func protectWindDownAvoidsMeetingsStaysInFutureAndUndoes() async throws {
        let dayStart = Date(timeIntervalSince1970: 1_800_000_000)
        // Lookback starts at +10:00, now is +10:30 (leaving 10:00..10:30 free in the past!),
        // and meeting occupies +10:30..+11:30 so ignoring meetings would place the walk at 10:30.
        let now = dayStart.addingTimeInterval(10.5 * 3600)
        let windDown = DateInterval(start: dayStart.addingTimeInterval(22 * 3600), duration: 1800)
        let fixture = makeFixture(dayStart: dayStart, now: now, windDown: windDown)
        await fixture.planner.load()
        await fixture.planner.connect()
        fixture.planner.selected = ["cal-work"]

        let shortNight = SleepRecord(durationHours: 5.5, bedtimeHour24: 24.5)
        await fixture.planner.protectWindDown(sleep: shortNight, during: windDown)

        let updated = try await fixture.repository.fetchAll()
        let movedWalk = try #require(updated.first(where: { $0.id == fixture.walk.id }))
        let keptGym = try #require(updated.first(where: { $0.id == fixture.gym.id }))

        #expect(movedWalk.startDate >= now)
        #expect(movedWalk.endDate <= windDown.start)
        let avoidsMeeting = movedWalk.endDate <= fixture.meeting.startDate ||
            movedWalk.startDate >= fixture.meeting.endDate
        #expect(avoidsMeeting)
        #expect(keptGym == fixture.gym)
        #expect(!fixture.planner.undoHistory.isEmpty)

        await fixture.planner.undo()
        let restored = try await fixture.repository.fetchAll()
        #expect(restored.first(where: { $0.id == fixture.walk.id }) == fixture.walk)
    }

    @Test("AC-1 (#57): empty calendar selection never reads unselected calendars")
    func emptyCalendarSelectionSkipsBusyWindowRead() async throws {
        let dayStart = Date(timeIntervalSince1970: 1_800_000_000)
        let now = dayStart.addingTimeInterval(10.5 * 3600)
        let windDown = DateInterval(start: dayStart.addingTimeInterval(22 * 3600), duration: 1800)
        let fixture = makeFixture(dayStart: dayStart, now: now, windDown: windDown, failBusyReads: true)
        await fixture.planner.load()
        fixture.planner.selected = []

        let shortNight = SleepRecord(durationHours: 5.5, bedtimeHour24: 22.5)
        await fixture.planner.protectWindDown(sleep: shortNight, during: windDown)

        let updated = try await fixture.repository.fetchAll()
        let movedWalk = try #require(updated.first(where: { $0.id == fixture.walk.id }))
        #expect(movedWalk.startDate >= now)
        #expect(movedWalk.endDate <= windDown.start)
    }

    @Test("AC-1 (#57): nextWindDownInterval preserves 22:30 wall-clock across Warsaw DST transitions")
    func nextWindDownIntervalPreservesWallClockAcrossDST() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Warsaw"))
        let sleep = SleepRecord(durationHours: 5.5, bedtimeHour24: 24.5)

        let springMorning = try #require(calendar.date(from: DateComponents(
            year: 2026, month: 3, day: 29, hour: 9, minute: 0
        )))
        let fallMorning = try #require(calendar.date(from: DateComponents(
            year: 2026, month: 10, day: 25, hour: 9, minute: 0
        )))
        let lateEvening = try #require(calendar.date(from: DateComponents(
            year: 2026, month: 10, day: 25, hour: 23, minute: 0
        )))

        let springStart = SleepWindDownPlanner.nextWindDownInterval(
            for: sleep, referenceDate: springMorning, calendar: calendar
        ).start
        let fallStart = SleepWindDownPlanner.nextWindDownInterval(
            for: sleep, referenceDate: fallMorning, calendar: calendar
        ).start
        let nextDayStart = SleepWindDownPlanner.nextWindDownInterval(
            for: sleep, referenceDate: lateEvening, calendar: calendar
        ).start

        let springParts = calendar.dateComponents([.day, .hour, .minute], from: springStart)
        let fallParts = calendar.dateComponents([.day, .hour, .minute], from: fallStart)
        let nextParts = calendar.dateComponents([.day, .hour, .minute], from: nextDayStart)

        #expect(springParts.day == 29 && springParts.hour == 22 && springParts.minute == 30)
        #expect(fallParts.day == 25 && fallParts.hour == 22 && fallParts.minute == 30)
        #expect(nextParts.day == 26 && nextParts.hour == 22 && nextParts.minute == 30)

        let carrySleep = SleepRecord(durationHours: 5.5, bedtimeHour24: 22.999)
        let carryStart = SleepWindDownPlanner.nextWindDownInterval(
            for: carrySleep, referenceDate: springMorning, calendar: calendar
        ).start
        let carryParts = calendar.dateComponents([.day, .hour, .minute], from: carryStart)
        #expect(carryParts.day == 29 && carryParts.hour == 23 && carryParts.minute == 0)
    }

    private struct WindDownFixture {
        let planner: CalendarPlanner
        let repository: ActivityPlanRepository
        let walk: PlannedActivityBlock
        let gym: PlannedActivityBlock
        let meeting: CalendarBusyWindow
    }

    private func makeFixture(
        dayStart: Date,
        now: Date,
        windDown: DateInterval,
        failBusyReads: Bool = false
    ) -> WindDownFixture {
        let walk = PlannedActivityBlock(
            id: UUID(uuid: (57, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)),
            activityKind: .walk,
            startDate: windDown.start.addingTimeInterval(300),
            endDate: windDown.start.addingTimeInterval(1200),
            calendarEventId: failBusyReads ? nil : "evt-walk-57",
            targetCalendarId: failBusyReads ? nil : "cal-work",
            createdAt: dayStart
        )
        let gym = PlannedActivityBlock(
            id: UUID(uuid: (57, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2)),
            activityKind: .gym,
            startDate: dayStart.addingTimeInterval(18 * 3600),
            endDate: dayStart.addingTimeInterval(19 * 3600),
            calendarEventId: "evt-gym-57",
            targetCalendarId: "cal-work",
            createdAt: dayStart
        )
        let meeting = CalendarBusyWindow(
            id: "meeting-57",
            calendarId: "cal-work",
            title: "Team Sync",
            startDate: dayStart.addingTimeInterval(10.5 * 3600),
            endDate: dayStart.addingTimeInterval(11.5 * 3600)
        )
        let repository = ActivityPlanRepository(file: nil, initialPlans: [walk, gym])
        let source = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "cal-work", title: "Work")],
            busyWindows: [meeting],
            ownedPlans: [walk, gym],
            shouldThrowError: failBusyReads
        )
        return WindDownFixture(
            planner: CalendarPlanner(repository: repository, source: source, now: { now }),
            repository: repository,
            walk: walk,
            gym: gym,
            meeting: meeting
        )
    }
}
