import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("CalendarSlotPlanner Deterministic Evals")
struct CalendarSlotPlannerTests {
    private let baseDay = Date(timeIntervalSince1970: 1_760_000_000)

    private func makeUTCDate(hour: Int, minute: Int = 0) -> Date {
        CalendarSlotPlanner().resolveLocalTime(
            hour: hour,
            minute: minute,
            on: baseDay,
            timeZoneIdentifier: "UTC"
        )
    }

    @Test("AC-1: Merges overlapping, touching, and nested busy windows with buffer minutes")
    func mergesOverlappingTouchingAndNestedWindows() throws {
        let planner = CalendarSlotPlanner()
        let windows = try [
            CalendarBusyWindow(
                id: "1",
                calendarId: "work",
                startDate: makeUTCDate(hour: 10),
                endDate: makeUTCDate(hour: 11)
            ),
            CalendarBusyWindow(
                id: "2",
                calendarId: "work",
                startDate: makeUTCDate(hour: 11),
                endDate: makeUTCDate(hour: 12)
            ),
            CalendarBusyWindow(
                id: "3",
                calendarId: "personal",
                startDate: makeUTCDate(hour: 14),
                endDate: makeUTCDate(hour: 15)
            ),
            CalendarBusyWindow(
                id: "4",
                calendarId: "work",
                startDate: makeUTCDate(hour: 13, minute: 30),
                endDate: makeUTCDate(hour: 16)
            ),
            CalendarBusyWindow(
                id: "5",
                calendarId: "work",
                startDate: makeUTCDate(hour: 15, minute: 30),
                endDate: makeUTCDate(hour: 17)
            ),
        ]

        let mergedZero = planner.mergeBusyWindows(windows, bufferMinutes: 0)
        #expect(mergedZero.count == 2)
        #expect(mergedZero[0].startDate == makeUTCDate(hour: 10))
        #expect(mergedZero[0].endDate == makeUTCDate(hour: 12))
        #expect(mergedZero[1].startDate == makeUTCDate(hour: 13, minute: 30))
        #expect(mergedZero[1].endDate == makeUTCDate(hour: 17))

        let mergedBuffered = planner.mergeBusyWindows(windows, bufferMinutes: 15)
        #expect(mergedBuffered.count == 2)
        #expect(mergedBuffered[0].startDate == makeUTCDate(hour: 9, minute: 45))
        #expect(mergedBuffered[0].endDate == makeUTCDate(hour: 12, minute: 15))
        #expect(mergedBuffered[1].startDate == makeUTCDate(hour: 13, minute: 15))
        #expect(mergedBuffered[1].endDate == makeUTCDate(hour: 17, minute: 15))
    }

    @Test("AC-1: mergeBusyWindows clamps extreme bufferMinutes safely without integer overflow")
    func mergeBusyWindowsHandlesExtremeBufferSafely() throws {
        let planner = CalendarSlotPlanner()
        let meeting = try CalendarBusyWindow(
            id: "m",
            calendarId: "work",
            startDate: makeUTCDate(hour: 12),
            endDate: makeUTCDate(hour: 13)
        )

        let maxBuffered = planner.mergeBusyWindows([meeting], bufferMinutes: Int.max)
        #expect(maxBuffered.count == 1)
        #expect(maxBuffered[0].startDate == makeUTCDate(hour: 9))
        #expect(maxBuffered[0].endDate == makeUTCDate(hour: 16))

        let minBuffered = planner.mergeBusyWindows([meeting], bufferMinutes: Int.min)
        #expect(minBuffered.count == 1)
        #expect(minBuffered[0].startDate == makeUTCDate(hour: 12))
        #expect(minBuffered[0].endDate == makeUTCDate(hour: 13))
    }

    @Test("AC-1: Finds full gym slot when sufficient free time exists")
    func findsFullGymSlot() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 20.0,
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            bufferMinutes: 15
        )
        let busy = try [
            CalendarBusyWindow(
                id: "meeting",
                calendarId: "work",
                startDate: makeUTCDate(hour: 8),
                endDate: makeUTCDate(hour: 10)
            ),
        ]

        let recommendation = planner.recommendGymSlot(request: request, busyWindows: busy)
        guard case let .slot(block) = recommendation else {
            Issue.record("Expected .slot but got \(recommendation)")
            return
        }

        #expect(block.activityKind == .gym)
        #expect(block.durationMinutes == 60)
        #expect(block.startDate == makeUTCDate(hour: 10, minute: 15))
        #expect(block.endDate == makeUTCDate(hour: 11, minute: 15))
    }

    @Test("AC-1: Finds walking slot with preferred duration")
    func findsWalkSlot() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 7.0,
            dayEndHour24: 21.0,
            preferredWalkDurationMinutes: 30,
            bufferMinutes: 0
        )
        let busy = try [
            CalendarBusyWindow(
                id: "morning",
                calendarId: "work",
                startDate: makeUTCDate(hour: 7),
                endDate: makeUTCDate(hour: 9)
            ),
        ]

        let recommendation = planner.recommendWalkSlot(request: request, busyWindows: busy)
        guard case let .slot(block) = recommendation else {
            Issue.record("Expected .slot but got \(recommendation)")
            return
        }

        #expect(block.activityKind == .walk)
        #expect(block.durationMinutes == 30)
        #expect(block.startDate == makeUTCDate(hour: 9))
        #expect(block.endDate == makeUTCDate(hour: 9, minute: 30))
    }

    @Test("AC-2: Offers 15-minute Minimum Viable Session when 60-minute gym slot does not fit")
    func offersMVSFallbackWhenFullSlotFails() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 10.0,
            dayEndHour24: 13.0,
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            bufferMinutes: 15,
            allowMVSFallback: true
        )
        let busy = try [
            CalendarBusyWindow(
                id: "1",
                calendarId: "work",
                startDate: makeUTCDate(hour: 10),
                endDate: makeUTCDate(hour: 11, minute: 30)
            ),
            CalendarBusyWindow(
                id: "2",
                calendarId: "work",
                startDate: makeUTCDate(hour: 12, minute: 15),
                endDate: makeUTCDate(hour: 13)
            ),
        ]

        let recommendation = planner.recommendGymSlot(request: request, busyWindows: busy)
        guard case let .mvsFallback(block, explanation) = recommendation else {
            Issue.record("Expected .mvsFallback but got \(recommendation)")
            return
        }

        #expect(block.activityKind == .minimumViableSession)
        #expect(block.durationMinutes == 15)
        #expect(block.startDate == makeUTCDate(hour: 11, minute: 45))
        #expect(block.endDate == makeUTCDate(hour: 12))
        #expect(!explanation.isEmpty)
    }

    @Test("AC-2: Returns clean no-fit when free interval is under 15 minutes")
    func returnsNoFitWhenEven15MinutesDoesNotFit() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 10.0,
            dayEndHour24: 12.0,
            sleepWindDownHour24: 22.0,
            preferredGymDurationMinutes: 60,
            bufferMinutes: 15,
            allowMVSFallback: true
        )
        let busy = try [
            CalendarBusyWindow(
                id: "1",
                calendarId: "work",
                startDate: makeUTCDate(hour: 10),
                endDate: makeUTCDate(hour: 11)
            ),
            CalendarBusyWindow(
                id: "2",
                calendarId: "work",
                startDate: makeUTCDate(hour: 11, minute: 25),
                endDate: makeUTCDate(hour: 12)
            ),
        ]

        let recommendation = planner.recommendGymSlot(request: request, busyWindows: busy)
        guard case let .noFit(reason) = recommendation else {
            Issue.record("Expected .noFit but got \(recommendation)")
            return
        }
        #expect(!reason.isEmpty)
    }

    @Test("AC-3: Determinism check produces identical recommendations across repeated invocations")
    func determinismCheckProducesIdenticalResults() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(targetDate: baseDay, bufferMinutes: 10)
        let busy = try [
            CalendarBusyWindow(
                id: "m",
                calendarId: "w",
                startDate: makeUTCDate(hour: 10),
                endDate: makeUTCDate(hour: 11)
            ),
        ]

        let result1 = planner.planDay(request: request, busyWindows: busy)
        let result2 = planner.planDay(request: request, busyWindows: busy)

        #expect(result1 == result2)
        #expect(result1.gymRecommendation.block?.id == result2.gymRecommendation.block?.id)
        #expect(result1.walkRecommendation.block?.id == result2.walkRecommendation.block?.id)
    }
}
