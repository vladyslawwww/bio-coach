import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Test("Wind-down cannot move a walk into a slot occupied by another commitment")
func doesNotMoveWalkIntoOccupiedWindow() {
    let start = Date(timeIntervalSince1970: 1_760_000_000)
    let windDown = DateInterval(start: start + 12 * 3600, duration: 1800)
    let existing = PlannedActivityBlock(activityKind: .custom, startDate: start, endDate: windDown.start)
    let walk = PlannedActivityBlock(activityKind: .walk, startDate: windDown.start, endDate: windDown.end)

    #expect(SleepWindDownPlanner().plan(
        sleep: SleepRecord(durationHours: 5.5, bedtimeHour24: 22),
        windDown: windDown,
        activities: [existing, walk]
    ) == nil)
}

@Test("AC-1: Missing or corrected sleep evidence does not create a recovery change")
func sleepWindDownRequiresCurrentShortNightEvidence() {
    let planner = SleepWindDownPlanner()
    let start = Date(timeIntervalSince1970: 1_760_000_000)
    let interval = DateInterval(start: start, duration: 1800)
    let plans = [PlannedActivityBlock(activityKind: .walk, startDate: start, endDate: start + 900)]

    #expect(planner.plan(sleep: nil, windDown: interval, activities: plans) == nil)
    #expect(planner.plan(
        sleep: SleepRecord(durationHours: 7.5, bedtimeHour24: 22),
        windDown: interval,
        activities: plans
    ) == nil)
}

@Test("AC-1: A short night protects wind-down and moves only conflicting flexible plans")
func shortNightMovesFlexiblePlansAndPreservesWorkout() throws {
    let start = Date(timeIntervalSince1970: 1_760_000_000)
    let windDown = DateInterval(start: start + 6 * 3600, duration: 1800)
    let walk = PlannedActivityBlock(
        activityKind: .walk,
        startDate: start + 6 * 3600,
        endDate: start + 6 * 3600 + 900
    )
    let standing = PlannedActivityBlock(
        activityKind: .standingBreak,
        startDate: start + 6 * 3600 + 300,
        endDate: start + 6 * 3600 + 600
    )
    let conditioning = PlannedActivityBlock(
        activityKind: .conditioning,
        startDate: start + 6 * 3600 + 900,
        endDate: start + 6 * 3600 + 1800
    )
    let workout = PlannedActivityBlock(
        activityKind: .gym,
        startDate: start + 2 * 3600,
        endDate: start + 3 * 3600
    )
    let mvs = PlannedActivityBlock(
        activityKind: .minimumViableSession,
        startDate: start + 3 * 3600,
        endDate: start + 3 * 3600 + 900
    )

    let result = try #require(SleepWindDownPlanner().plan(
        sleep: SleepRecord(durationHours: 5.5, bedtimeHour24: 22),
        windDown: windDown,
        activities: [walk, standing, conditioning, workout, mvs]
    ))

    #expect(result.prioritizesWindDown)
    #expect(result.rescheduledActivities.map(\.id) == [walk.id, standing.id, conditioning.id])
    #expect(result.rescheduledActivities.allSatisfy { $0.endDate <= windDown.start })
    #expect(result.preservedActivities == [workout, mvs])
}

@Test("Next wind-down interval advances to tomorrow when referenceDate equals exact target start")
func nextWindDownIntervalAdvancesOnExactStartBoundary() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
    let exactTarget = try #require(
        calendar.date(from: DateComponents(year: 2026, month: 5, day: 10, hour: 22, minute: 0))
    )
    let window = SleepWindDownPlanner.nextWindDownInterval(
        for: SleepRecord(durationHours: 6.0, bedtimeHour24: 22.0),
        referenceDate: exactTarget,
        calendar: calendar
    )
    #expect(window.start > exactTarget)
    #expect(calendar.component(.day, from: window.start) == 11)
}

@Test("AC-1: A bedtime at hour 24 uses the evening fallback")
func windDownAtDayBoundary() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
    let start = Date(timeIntervalSince1970: 0)
    let window = SleepWindDownPlanner.nextWindDownInterval(
        for: SleepRecord(durationHours: 6, bedtimeHour24: 24),
        referenceDate: start,
        calendar: calendar
    )
    #expect(window.start == start + 81000)
}
