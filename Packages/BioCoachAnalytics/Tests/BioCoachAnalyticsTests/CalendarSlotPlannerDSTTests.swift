import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("CalendarSlotPlanner DST & Day Schedule Evals")
struct CalendarSlotPlannerDSTTests {
    private let baseDay = Date(timeIntervalSince1970: 1_760_000_000)

    private func makeUTCDate(hour: Int, minute: Int = 0) -> Date {
        CalendarSlotPlanner().resolveLocalTime(
            hour: hour,
            minute: minute,
            on: baseDay,
            timeZoneIdentifier: "UTC"
        )
    }

    private func makeWarsawDate(year: Int, month: Int, day: Int, hour: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Warsaw") ?? .gmt
        let components = DateComponents(
            timeZone: calendar.timeZone,
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: 0,
            second: 0
        )
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }

    @Test("AC-1: Spring-forward DST keeps 07:00-21:00 local wall-clock hours in Europe/Warsaw")
    func preservesWallClockHoursOnSpringForwardDST() throws {
        let planner = CalendarSlotPlanner()
        let springNoon = makeWarsawDate(year: 2026, month: 3, day: 29, hour: 12)
        let request = try CalendarPlanRequest(
            targetDate: springNoon,
            timeZoneIdentifier: "Europe/Warsaw",
            dayStartHour24: 7.0,
            dayEndHour24: 21.0,
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            preferredWalkDurationMinutes: 30,
            bufferMinutes: 15
        )

        let window = planner.planningWindow(for: request)
        let expectedStart = makeWarsawDate(year: 2026, month: 3, day: 29, hour: 7)
        let expectedEnd = makeWarsawDate(year: 2026, month: 3, day: 29, hour: 21)
        #expect(window.startDate == expectedStart)
        #expect(window.endDate == expectedEnd)
        #expect(window.durationMinutes == 14 * 60)

        let gym = planner.recommendGymSlot(request: request, busyWindows: [])
        #expect(gym.block?.startDate == expectedStart)
        #expect(gym.block?.endDate == makeWarsawDate(year: 2026, month: 3, day: 29, hour: 8))

        // Spanning the skipped 02:00-03:00 hour yields 2 elapsed hours between 01:00 and 04:00.
        let acrossJump = try CalendarPlanRequest(
            targetDate: springNoon,
            timeZoneIdentifier: "Europe/Warsaw",
            dayStartHour24: 1.0,
            dayEndHour24: 4.0,
            sleepWindDownHour24: 22.0
        )
        #expect(planner.planningWindow(for: acrossJump).durationMinutes == 120)
    }

    @Test("AC-1: Fall-back DST keeps 07:00-21:00 local wall-clock hours in Europe/Warsaw")
    func preservesWallClockHoursOnFallBackDST() throws {
        let planner = CalendarSlotPlanner()
        let fallNoon = makeWarsawDate(year: 2026, month: 10, day: 25, hour: 12)
        let request = try CalendarPlanRequest(
            targetDate: fallNoon,
            timeZoneIdentifier: "Europe/Warsaw",
            dayStartHour24: 7.0,
            dayEndHour24: 21.0,
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            preferredWalkDurationMinutes: 30,
            bufferMinutes: 15
        )

        let window = planner.planningWindow(for: request)
        let expectedStart = makeWarsawDate(year: 2026, month: 10, day: 25, hour: 7)
        let expectedEnd = makeWarsawDate(year: 2026, month: 10, day: 25, hour: 21)
        #expect(window.startDate == expectedStart)
        #expect(window.endDate == expectedEnd)
        #expect(window.durationMinutes == 14 * 60)

        let gym = planner.recommendGymSlot(request: request, busyWindows: [])
        #expect(gym.block?.startDate == expectedStart)
        #expect(gym.block?.endDate == makeWarsawDate(year: 2026, month: 10, day: 25, hour: 8))

        // Spanning the repeated 02:00-03:00 hour yields 4 elapsed hours between 01:00 and 04:00.
        let acrossRepeat = try CalendarPlanRequest(
            targetDate: fallNoon,
            timeZoneIdentifier: "Europe/Warsaw",
            dayStartHour24: 1.0,
            dayEndHour24: 4.0,
            sleepWindDownHour24: 22.0
        )
        #expect(planner.planningWindow(for: acrossRepeat).durationMinutes == 240)
    }

    @Test("AC-3: planDay reserves gym before walk so empty-day recommendations never overlap")
    func planDayEmptyDayProducesNonOverlappingIntervals() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 18.0,
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            preferredWalkDurationMinutes: 30,
            bufferMinutes: 15
        )

        let result = planner.planDay(request: request, busyWindows: [])
        guard
            case let .slot(gym) = result.gymRecommendation,
            case let .slot(walk) = result.walkRecommendation
        else {
            Issue.record("Expected both gym and walk slots on empty day")
            return
        }

        #expect(gym.startDate == makeUTCDate(hour: 8))
        #expect(gym.endDate == makeUTCDate(hour: 9))
        #expect(walk.startDate == makeUTCDate(hour: 9))
        #expect(walk.endDate == makeUTCDate(hour: 9, minute: 30))
        #expect(!gym.overlaps(walk))
    }

    @Test("AC-3: planDay accounts for meetings and already-saved blocks when recomputing")
    func planDayRespectsMeetingsAndSavedBlocks() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            dayStartHour24: 8.0,
            dayEndHour24: 18.0
        )
        let busy = try [
            CalendarBusyWindow(
                id: "morning",
                calendarId: "work",
                startDate: makeUTCDate(hour: 9),
                endDate: makeUTCDate(hour: 12)
            ),
            CalendarBusyWindow(
                id: "afternoon",
                calendarId: "work",
                startDate: makeUTCDate(hour: 14),
                endDate: makeUTCDate(hour: 16)
            ),
        ]

        let initial = planner.planDay(request: request, busyWindows: busy)
        #expect(initial.freeIntervals.count == 3)
        guard
            case let .slot(gym) = initial.gymRecommendation,
            case let .slot(walk) = initial.walkRecommendation
        else {
            Issue.record("Expected exact gym and walk slots around meetings")
            return
        }
        #expect(gym.startDate == makeUTCDate(hour: 12, minute: 15))
        #expect(gym.endDate == makeUTCDate(hour: 13, minute: 15))
        #expect(walk.startDate == makeUTCDate(hour: 8))
        #expect(walk.endDate == makeUTCDate(hour: 8, minute: 30))
        #expect(!gym.overlaps(walk))

        let recomputed = planner.planDay(request: request, busyWindows: busy, existingBlocks: [gym])
        guard case let .slot(nextGym) = recomputed.gymRecommendation else {
            Issue.record("Expected recomputed gym slot in afternoon")
            return
        }
        #expect(nextGym.startDate == makeUTCDate(hour: 16, minute: 15))
        #expect(nextGym.endDate == makeUTCDate(hour: 17, minute: 15))
        #expect(!nextGym.overlaps(gym))
    }

    private func makeLocalDate(
        timeZoneIdentifier: String,
        year: Int,
        month: Int,
        day: Int,
        hour: Int
    ) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        let tz = try #require(TimeZone(identifier: timeZoneIdentifier))
        calendar.timeZone = tz
        let components = DateComponents(
            timeZone: tz,
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: 0,
            second: 0
        )
        return try #require(calendar.date(from: components))
    }

    @Test("AC-1: America/Santiago midnight spring-forward resolves 24:00 to next local day start (1380 min)")
    func santiagoMidnightSpringForwardResolvesEndOfDayToNextMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Santiago"))
        let santiagoNoon = try makeLocalDate(
            timeZoneIdentifier: "America/Santiago",
            year: 2024,
            month: 9,
            day: 8,
            hour: 12
        )
        let expectedNextDayStart = try makeLocalDate(
            timeZoneIdentifier: "America/Santiago",
            year: 2024,
            month: 9,
            day: 9,
            hour: 0
        )

        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: santiagoNoon,
            timeZoneIdentifier: "America/Santiago",
            dayStartHour24: 0.0,
            dayEndHour24: 24.0,
            sleepWindDownHour24: 24.0
        )

        let window = planner.planningWindow(for: request)
        #expect(window.startDate == calendar.startOfDay(for: santiagoNoon))
        #expect(window.endDate == expectedNextDayStart)
        #expect(window.durationMinutes == 1380)

        let resolved24 = planner.resolveLocalTime(
            hour: 24,
            minute: 0,
            on: santiagoNoon,
            timeZoneIdentifier: "America/Santiago"
        )
        #expect(resolved24 == expectedNextDayStart)
    }
}
