import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("CalendarSlotPlanner Boundary & Edge Case Evals")
struct CalendarSlotPlannerEdgeCaseTests {
    private let baseDay = Date(timeIntervalSince1970: 1_760_000_000)

    private func makeUTCDate(hour: Int, minute: Int = 0) -> Date {
        CalendarSlotPlanner().resolveLocalTime(
            hour: hour,
            minute: minute,
            on: baseDay,
            timeZoneIdentifier: "UTC"
        )
    }

    @Test("AC-1: Exactly 60-minute free window matches preferred gym duration")
    func exactSixtyMinuteWindowMatchesGymDuration() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 10.0,
            dayEndHour24: 11.0,
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            bufferMinutes: 0
        )

        let recommendation = planner.recommendGymSlot(request: request, busyWindows: [])
        guard case let .slot(block) = recommendation else {
            Issue.record("Expected .slot for exact 60-minute window but got \(recommendation)")
            return
        }

        #expect(block.activityKind == .gym)
        #expect(block.durationMinutes == 60)
        #expect(block.startDate == makeUTCDate(hour: 10))
        #expect(block.endDate == makeUTCDate(hour: 11))
    }

    @Test("AC-1: Exactly 30-minute free window matches preferred walk duration")
    func exactThirtyMinuteWindowMatchesWalkDuration() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 10.0,
            dayEndHour24: 10.5,
            sleepWindDownHour24: 22.0,
            preferredWalkDurationMinutes: 30,
            bufferMinutes: 0
        )

        let recommendation = planner.recommendWalkSlot(request: request, busyWindows: [])
        guard case let .slot(block) = recommendation else {
            Issue.record("Expected .slot for exact 30-minute window but got \(recommendation)")
            return
        }

        #expect(block.activityKind == .walk)
        #expect(block.durationMinutes == 30)
    }

    @Test("AC-1: Short 15-minute walk fallback preserves .walk identity and distinct ID from gym MVS")
    func walkFallbackPreservesWalkKindAndDistinctId() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 10.0,
            dayEndHour24: 10.25,
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            preferredWalkDurationMinutes: 30,
            bufferMinutes: 0,
            allowMVSFallback: true
        )

        let walkRec = planner.recommendWalkSlot(request: request, busyWindows: [])
        let gymRec = planner.recommendGymSlot(request: request, busyWindows: [])

        guard
            case let .mvsFallback(walkBlock, _) = walkRec,
            case let .mvsFallback(gymBlock, _) = gymRec
        else {
            Issue.record("Expected short walk fallback and gym MVS fallback for 15-minute window")
            return
        }

        #expect(walkBlock.activityKind == .walk)
        #expect(walkBlock.durationMinutes == 15)
        #expect(gymBlock.activityKind == .minimumViableSession)
        #expect(walkBlock.id != gymBlock.id)
    }

    @Test("AC-2: Returns clean no-fit when free interval is 14 minutes")
    func returnsNoFitWhenIntervalIs14Minutes() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 10.0,
            dayEndHour24: 10.0 + (14.0 / 60.0),
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            preferredWalkDurationMinutes: 30,
            bufferMinutes: 0,
            allowMVSFallback: true
        )

        let gymRec = planner.recommendGymSlot(request: request, busyWindows: [])
        guard case .noFit = gymRec else {
            Issue.record("Expected .noFit for 14-minute gym window but got \(gymRec)")
            return
        }

        let walkRec = planner.recommendWalkSlot(request: request, busyWindows: [])
        guard case .noFit = walkRec else {
            Issue.record("Expected .noFit for 14-minute walk window but got \(walkRec)")
            return
        }
    }

    @Test("AC-3: Event starting at planningStart does not produce leading zero-duration interval")
    func eventAtPlanningStartDoesNotProduceZeroDurationInterval() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 12.0,
            sleepWindDownHour24: 22.0,
            bufferMinutes: 0
        )
        let busy = try [
            CalendarBusyWindow(
                id: "start",
                calendarId: "w",
                startDate: makeUTCDate(hour: 8),
                endDate: makeUTCDate(hour: 9)
            ),
        ]

        let intervals = planner.findFreeIntervals(request: request, busyWindows: busy)
        #expect(intervals.count == 1)
        #expect(intervals[0].startDate == makeUTCDate(hour: 9))
        #expect(intervals[0].endDate == makeUTCDate(hour: 12))
    }

    @Test("AC-3: Event ending at effectiveEnd does not produce trailing zero-duration interval")
    func eventAtEffectiveEndDoesNotProduceZeroDurationInterval() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 18.0,
            sleepWindDownHour24: 22.0,
            bufferMinutes: 0
        )
        let busy = try [
            CalendarBusyWindow(
                id: "end",
                calendarId: "w",
                startDate: makeUTCDate(hour: 15),
                endDate: makeUTCDate(hour: 18)
            ),
        ]

        let intervals = planner.findFreeIntervals(request: request, busyWindows: busy)
        #expect(intervals.count == 1)
        #expect(intervals[0].startDate == makeUTCDate(hour: 8))
        #expect(intervals[0].endDate == makeUTCDate(hour: 15))
    }

    @Test("AC-3: Events at and past effectiveEnd break loop without creating spurious windows")
    func eventsAtAndPastEffectiveEndBreakLoop() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 18.0,
            sleepWindDownHour24: 18.0,
            bufferMinutes: 0
        )
        let busy = try [
            CalendarBusyWindow(
                id: "1",
                calendarId: "w",
                startDate: makeUTCDate(hour: 18),
                endDate: makeUTCDate(hour: 19)
            ),
            CalendarBusyWindow(
                id: "2",
                calendarId: "w",
                startDate: makeUTCDate(hour: 20),
                endDate: makeUTCDate(hour: 21)
            ),
        ]

        let intervals = planner.findFreeIntervals(request: request, busyWindows: busy)
        #expect(intervals.count == 1)
        #expect(intervals[0].startDate == makeUTCDate(hour: 8))
        #expect(intervals[0].endDate == makeUTCDate(hour: 18))
    }

    @Test("AC-3: Respects sleep wind-down cutoff and buffer-expanded fetch range")
    func enforcesSleepWindDownCutoffAndFetchRange() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 23.0,
            sleepWindDownHour24: 21.0,
            preferredGymDurationMinutes: 60,
            bufferMinutes: 15,
            allowMVSFallback: true
        )

        let fetchRange = planner.fetchRange(for: request)
        #expect(fetchRange.startDate == makeUTCDate(hour: 7, minute: 45))
        #expect(fetchRange.endDate == makeUTCDate(hour: 21, minute: 15))

        // When wind-down cutoff is at or before dayStart, planning window is empty and fetchRange does not
        // expand.
        let closedRequest = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 10.0,
            dayEndHour24: 20.0,
            sleepWindDownHour24: 10.0,
            bufferMinutes: 15
        )
        let closedFetch = planner.fetchRange(for: closedRequest)
        #expect(closedFetch.startDate == makeUTCDate(hour: 10))
        #expect(closedFetch.endDate == makeUTCDate(hour: 10))
        #expect(planner.findFreeIntervals(request: closedRequest, busyWindows: []).isEmpty)

        let busy = try [
            CalendarBusyWindow(
                id: "day",
                calendarId: "work",
                startDate: makeUTCDate(hour: 8),
                endDate: makeUTCDate(hour: 20, minute: 30)
            ),
        ]

        let recommendation = planner.recommendGymSlot(request: request, busyWindows: busy)
        guard case let .mvsFallback(block, _) = recommendation else {
            Issue.record("Expected .mvsFallback ending before 21:00 but got \(recommendation)")
            return
        }

        #expect(block.startDate == makeUTCDate(hour: 20, minute: 45))
        #expect(block.endDate == makeUTCDate(hour: 21))
    }
}
