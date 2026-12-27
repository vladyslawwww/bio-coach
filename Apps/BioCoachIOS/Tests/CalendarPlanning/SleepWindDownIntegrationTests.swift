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
    @Test("AC-1 (#57): protectWindDown avoids selected meetings, stays in future, preserves workout, undoes")
    func protectWindDownAvoidsMeetingsStaysInFutureAndUndoes() async throws {
        let dayStart = Date(timeIntervalSince1970: 1_800_000_000)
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

    @Test("AC-1 (#57): nextWindDownInterval targets upcoming evening for post-midnight or stale sleep")
    func nextWindDownIntervalTargetsUpcomingEvening() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let dayStart = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        let lateEvening = dayStart.addingTimeInterval(23 * 3600)
        let postMidnightSleep = SleepRecord(durationHours: 5.5, bedtimeHour24: 24.5)

        let morningInterval = SleepWindDownPlanner.nextWindDownInterval(
            for: postMidnightSleep,
            referenceDate: dayStart.addingTimeInterval(9 * 3600),
            calendar: calendar
        )
        let afterWindDownInterval = SleepWindDownPlanner.nextWindDownInterval(
            for: postMidnightSleep,
            referenceDate: lateEvening,
            calendar: calendar
        )

        #expect(morningInterval.start == dayStart.addingTimeInterval(22.5 * 3600))
        #expect(afterWindDownInterval.start == dayStart.addingTimeInterval((24 + 22.5) * 3600))
        #expect(afterWindDownInterval.start > lateEvening)
    }

    private struct WindDownFixture {
        let planner: CalendarPlanner
        let repository: ActivityPlanRepository
        let walk: PlannedActivityBlock
        let gym: PlannedActivityBlock
        let meeting: CalendarBusyWindow
    }

    private func makeFixture(dayStart: Date, now: Date, windDown: DateInterval) -> WindDownFixture {
        let walk = PlannedActivityBlock(
            id: UUID(uuid: (57, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)),
            activityKind: .walk,
            startDate: windDown.start.addingTimeInterval(300),
            endDate: windDown.start.addingTimeInterval(1200),
            calendarEventId: "evt-walk-57",
            targetCalendarId: "cal-work",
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
            startDate: dayStart.addingTimeInterval(10 * 3600),
            endDate: dayStart.addingTimeInterval(11.5 * 3600)
        )
        let repository = ActivityPlanRepository(file: nil, initialPlans: [walk, gym])
        let source = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "cal-work", title: "Work")],
            busyWindows: [meeting],
            ownedPlans: [walk, gym]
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
