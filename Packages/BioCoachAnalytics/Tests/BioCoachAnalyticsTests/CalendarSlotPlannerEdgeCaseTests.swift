import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("CalendarSlotPlanner Boundary & Edge Case Evals")
struct CalendarSlotPlannerEdgeCaseTests {
    private let baseDay = Date(timeIntervalSince1970: 1_760_000_000)

    private func makeDate(hour: Double) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? TimeZone.gmt
        let startOfDay = calendar.startOfDay(for: baseDay)
        return startOfDay.addingTimeInterval(hour * 3600.0)
    }

    @Test("AC-1: Exactly 60-minute free window matches preferred gym duration")
    func exactSixtyMinuteWindowMatchesGymDuration() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(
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
        #expect(block.startDate == makeDate(hour: 10.0))
        #expect(block.endDate == makeDate(hour: 11.0))
    }

    @Test("AC-1: Exactly 30-minute free window matches preferred walk duration")
    func exactThirtyMinuteWindowMatchesWalkDuration() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(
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

    @Test("AC-1: Walk falls back to 15-minute MVS when 30-minute slot does not fit")
    func walkFallsBackTo15MinuteMVS() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 10.0,
            dayEndHour24: 10.25,
            sleepWindDownHour24: 22.0,
            preferredWalkDurationMinutes: 30,
            bufferMinutes: 0,
            allowMVSFallback: true
        )

        let recommendation = planner.recommendWalkSlot(request: request, busyWindows: [])
        guard case let .mvsFallback(block, _) = recommendation else {
            Issue.record("Expected .mvsFallback for 15-minute walk window but got \(recommendation)")
            return
        }

        #expect(block.activityKind == .minimumViableSession)
        #expect(block.durationMinutes == 15)
    }

    @Test("AC-2: Returns clean no-fit when free interval is 14 minutes")
    func returnsNoFitWhenIntervalIs14Minutes() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 10.0,
            dayEndHour24: 10.2333333,
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            bufferMinutes: 0,
            allowMVSFallback: true
        )

        let recommendation = planner.recommendGymSlot(request: request, busyWindows: [])
        guard case .noFit = recommendation else {
            Issue.record("Expected .noFit for 14-minute window but got \(recommendation)")
            return
        }
    }

    @Test("AC-3: Event starting at planningStart does not produce leading zero-duration interval")
    func eventAtPlanningStartDoesNotProduceZeroDurationInterval() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 12.0,
            sleepWindDownHour24: 22.0,
            bufferMinutes: 0
        )

        let busy = [
            CalendarBusyWindow(
                id: "start",
                calendarId: "w",
                startDate: makeDate(hour: 8.0),
                endDate: makeDate(hour: 9.0)
            ),
        ]

        let intervals = planner.findFreeIntervals(request: request, busyWindows: busy)
        #expect(intervals.count == 1)
        #expect(intervals[0].startDate == makeDate(hour: 9.0))
        #expect(intervals[0].endDate == makeDate(hour: 12.0))
    }

    @Test("AC-3: Event ending at effectiveEnd does not produce trailing zero-duration interval")
    func eventAtEffectiveEndDoesNotProduceZeroDurationInterval() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 18.0,
            sleepWindDownHour24: 22.0,
            bufferMinutes: 0
        )

        let busy = [
            CalendarBusyWindow(
                id: "end",
                calendarId: "w",
                startDate: makeDate(hour: 15.0),
                endDate: makeDate(hour: 18.0)
            ),
        ]

        let intervals = planner.findFreeIntervals(request: request, busyWindows: busy)
        #expect(intervals.count == 1)
        #expect(intervals[0].startDate == makeDate(hour: 8.0))
        #expect(intervals[0].endDate == makeDate(hour: 15.0))
    }

    @Test("AC-3: Events at and past effectiveEnd break loop without creating spurious windows")
    func eventsAtAndPastEffectiveEndBreakLoop() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 18.0,
            sleepWindDownHour24: 18.0,
            bufferMinutes: 0
        )

        let busy = [
            CalendarBusyWindow(
                id: "1",
                calendarId: "w",
                startDate: makeDate(hour: 18.0),
                endDate: makeDate(hour: 19.0)
            ),
            CalendarBusyWindow(
                id: "2",
                calendarId: "w",
                startDate: makeDate(hour: 20.0),
                endDate: makeDate(hour: 21.0)
            ),
        ]

        let intervals = planner.findFreeIntervals(request: request, busyWindows: busy)
        #expect(intervals.count == 1)
        #expect(intervals[0].startDate == makeDate(hour: 8.0))
        #expect(intervals[0].endDate == makeDate(hour: 18.0))
    }

    @Test("AC-3: Respects sleep wind-down cutoff and never suggests gym block past cutoff")
    func enforcesSleepWindDownCutoff() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 23.0,
            sleepWindDownHour24: 21.0,
            preferredGymDurationMinutes: 60,
            bufferMinutes: 0,
            allowMVSFallback: true
        )

        let busy = [
            CalendarBusyWindow(
                id: "day",
                calendarId: "work",
                startDate: makeDate(hour: 8.0),
                endDate: makeDate(hour: 20.5)
            ),
        ]

        let recommendation = planner.recommendGymSlot(request: request, busyWindows: busy)
        guard case let .mvsFallback(block, _) = recommendation else {
            Issue.record("Expected .mvsFallback ending before 21:00 but got \(recommendation)")
            return
        }

        #expect(block.endDate <= makeDate(hour: 21.0))
    }
}
