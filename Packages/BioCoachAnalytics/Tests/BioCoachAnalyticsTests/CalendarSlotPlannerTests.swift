import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("CalendarSlotPlanner Deterministic Evals")
struct CalendarSlotPlannerTests {
    private let baseDay = Date(timeIntervalSince1970: 1_760_000_000)

    private func makeDate(hour: Double) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? TimeZone.gmt
        let startOfDay = calendar.startOfDay(for: baseDay)
        return startOfDay.addingTimeInterval(hour * 3600.0)
    }

    @Test("AC-1: Merges overlapping, touching, and nested busy windows with buffer minutes")
    func mergesOverlappingTouchingAndNestedWindows() {
        let planner = CalendarSlotPlanner()

        let windows: [CalendarBusyWindow] = [
            CalendarBusyWindow(
                id: "1",
                calendarId: "work",
                startDate: makeDate(hour: 10.0),
                endDate: makeDate(hour: 11.0)
            ),
            CalendarBusyWindow(
                id: "2",
                calendarId: "work",
                startDate: makeDate(hour: 11.0),
                endDate: makeDate(hour: 12.0)
            ),
            CalendarBusyWindow(
                id: "3",
                calendarId: "personal",
                startDate: makeDate(hour: 14.0),
                endDate: makeDate(hour: 15.0)
            ),
            CalendarBusyWindow(
                id: "4",
                calendarId: "work",
                startDate: makeDate(hour: 13.5),
                endDate: makeDate(hour: 16.0)
            ),
            CalendarBusyWindow(
                id: "5",
                calendarId: "work",
                startDate: makeDate(hour: 15.5),
                endDate: makeDate(hour: 17.0)
            ),
        ]

        let mergedZeroBuffer = planner.mergeBusyWindows(windows, bufferMinutes: 0)
        #expect(mergedZeroBuffer.count == 2)
        #expect(mergedZeroBuffer[0].startDate == makeDate(hour: 10.0))
        #expect(mergedZeroBuffer[0].endDate == makeDate(hour: 12.0))
        #expect(mergedZeroBuffer[1].startDate == makeDate(hour: 13.5))
        #expect(mergedZeroBuffer[1].endDate == makeDate(hour: 17.0))

        let mergedWithBuffer = planner.mergeBusyWindows(windows, bufferMinutes: 15)
        #expect(mergedWithBuffer.count == 2)
        #expect(mergedWithBuffer[0].startDate == makeDate(hour: 9.75))
        #expect(mergedWithBuffer[0].endDate == makeDate(hour: 12.25))
        #expect(mergedWithBuffer[1].startDate == makeDate(hour: 13.25))
        #expect(mergedWithBuffer[1].endDate == makeDate(hour: 17.25))
    }

    @Test("AC-1: Finds full gym slot when sufficient free time exists")
    func findsFullGymSlot() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 20.0,
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            bufferMinutes: 15
        )

        let busy = [
            CalendarBusyWindow(
                id: "meeting",
                calendarId: "work",
                startDate: makeDate(hour: 8.0),
                endDate: makeDate(hour: 10.0)
            ),
        ]

        let recommendation = planner.recommendGymSlot(request: request, busyWindows: busy)
        guard case let .slot(block) = recommendation else {
            Issue.record("Expected .slot but got \(recommendation)")
            return
        }

        #expect(block.activityKind == .gym)
        #expect(block.durationMinutes == 60)
        #expect(block.startDate == makeDate(hour: 10.25))
        #expect(block.endDate == makeDate(hour: 11.25))
    }

    @Test("AC-1: Finds walking slot with preferred duration")
    func findsWalkSlot() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 7.0,
            dayEndHour24: 21.0,
            preferredWalkDurationMinutes: 30,
            bufferMinutes: 0
        )

        let busy = [
            CalendarBusyWindow(
                id: "morning",
                calendarId: "work",
                startDate: makeDate(hour: 7.0),
                endDate: makeDate(hour: 9.0)
            ),
        ]

        let recommendation = planner.recommendWalkSlot(request: request, busyWindows: busy)
        guard case let .slot(block) = recommendation else {
            Issue.record("Expected .slot but got \(recommendation)")
            return
        }

        #expect(block.activityKind == .walk)
        #expect(block.durationMinutes == 30)
        #expect(block.startDate == makeDate(hour: 9.0))
        #expect(block.endDate == makeDate(hour: 9.5))
    }

    @Test("AC-2: Offers 15-minute Minimum Viable Session when 60-minute gym slot does not fit")
    func offersMVSFallbackWhenFullSlotFails() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 10.0,
            dayEndHour24: 13.0,
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            bufferMinutes: 15,
            allowMVSFallback: true
        )

        let busy = [
            CalendarBusyWindow(
                id: "1",
                calendarId: "work",
                startDate: makeDate(hour: 10.0),
                endDate: makeDate(hour: 11.5)
            ),
            CalendarBusyWindow(
                id: "2",
                calendarId: "work",
                startDate: makeDate(hour: 12.25),
                endDate: makeDate(hour: 13.0)
            ),
        ]

        let recommendation = planner.recommendGymSlot(request: request, busyWindows: busy)
        guard case let .mvsFallback(block, explanation) = recommendation else {
            Issue.record("Expected .mvsFallback but got \(recommendation)")
            return
        }

        #expect(block.activityKind == .minimumViableSession)
        #expect(block.durationMinutes == 15)
        #expect(block.startDate == makeDate(hour: 11.75))
        #expect(block.endDate == makeDate(hour: 12.0))
        #expect(!explanation.isEmpty)
    }

    @Test("AC-2: Returns clean no-fit when free interval is under 15 minutes")
    func returnsNoFitWhenEven15MinutesDoesNotFit() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 10.0,
            dayEndHour24: 12.0,
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            bufferMinutes: 15,
            allowMVSFallback: true
        )

        let busy = [
            CalendarBusyWindow(
                id: "1",
                calendarId: "work",
                startDate: makeDate(hour: 10.0),
                endDate: makeDate(hour: 11.0)
            ),
            CalendarBusyWindow(
                id: "2",
                calendarId: "work",
                startDate: makeDate(hour: 11.4166667),
                endDate: makeDate(hour: 12.0)
            ),
        ]

        let recommendation = planner.recommendGymSlot(request: request, busyWindows: busy)
        guard case let .noFit(reason) = recommendation else {
            Issue.record("Expected .noFit but got \(recommendation)")
            return
        }

        #expect(!reason.isEmpty)
    }

    @Test("AC-3: PlanDay generates complete schedule with gym, walk, and free intervals")
    func planDayGeneratesCompleteDayResult() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 18.0,
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            preferredWalkDurationMinutes: 30,
            bufferMinutes: 15
        )

        let busy = [
            CalendarBusyWindow(
                id: "morning",
                calendarId: "work",
                startDate: makeDate(hour: 9.0),
                endDate: makeDate(hour: 12.0)
            ),
            CalendarBusyWindow(
                id: "afternoon",
                calendarId: "work",
                startDate: makeDate(hour: 14.0),
                endDate: makeDate(hour: 16.0)
            ),
        ]

        let result = planner.planDay(request: request, busyWindows: busy)
        #expect(result.freeIntervals.count >= 2)
        #expect(result.gymRecommendation.isRecommended)
        #expect(result.walkRecommendation.isRecommended)
    }

    @Test("AC-3: Determinism check produces identical recommendations across repeated invocations")
    func determinismCheckProducesIdenticalResults() {
        let planner = CalendarSlotPlanner()
        let request = CalendarPlanRequest(targetDate: baseDay, bufferMinutes: 10)
        let busy = [
            CalendarBusyWindow(
                id: "m",
                calendarId: "w",
                startDate: makeDate(hour: 10.0),
                endDate: makeDate(hour: 11.0)
            ),
        ]

        let result1 = planner.planDay(request: request, busyWindows: busy)
        let result2 = planner.planDay(request: request, busyWindows: busy)

        #expect(result1 == result2)
        #expect(result1.gymRecommendation.block?.id == result2.gymRecommendation.block?.id)
    }
}
