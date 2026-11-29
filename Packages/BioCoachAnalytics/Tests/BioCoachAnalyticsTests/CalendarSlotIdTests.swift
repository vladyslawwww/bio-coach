import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("CalendarSlotPlanner Deterministic IDs")
struct CalendarSlotIdTests {
    private let baseDay = Date(timeIntervalSince1970: 1_760_000_000)

    private func makeUTCDate(hour: Int, minute: Int = 0) -> Date {
        CalendarSlotPlanner().resolveLocalTime(
            hour: hour,
            minute: minute,
            on: baseDay,
            timeZoneIdentifier: "UTC"
        )
    }

    @Test("AC-2: Pre-1970 and extreme timestamps yield distinct deterministic block IDs without trapping")
    func pre1970AndExtremeStartsYieldDistinctIds() throws {
        let planner = CalendarSlotPlanner()
        let preRequestA = try CalendarPlanRequest(
            targetDate: Date(timeIntervalSince1970: -86400 * 10),
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 18.0
        )
        let preRequestB = try CalendarPlanRequest(
            targetDate: Date(timeIntervalSince1970: -86400 * 5),
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 18.0
        )

        let preBlockA = try #require(planner.recommendGymSlot(request: preRequestA, busyWindows: []).block)
        let preBlockB = try #require(planner.recommendGymSlot(request: preRequestB, busyWindows: []).block)
        #expect(preBlockA.id != preBlockB.id)
        #expect(preBlockA.id == planner.recommendGymSlot(request: preRequestA, busyWindows: []).block?.id)

        let farFuture = try CalendarPlanRequest(
            targetDate: Date(timeIntervalSince1970: 100_000_000_000),
            timeZoneIdentifier: "UTC"
        )
        let farPast = try CalendarPlanRequest(
            targetDate: Date(timeIntervalSince1970: -100_000_000_000),
            timeZoneIdentifier: "UTC"
        )
        let futureBlock = try #require(planner.recommendGymSlot(request: farFuture, busyWindows: []).block)
        let pastBlock = try #require(planner.recommendGymSlot(request: farPast, busyWindows: []).block)
        #expect(futureBlock.id != pastBlock.id)
    }

    @Test("AC-2: Subsecond start timestamps produce distinct deterministic block IDs")
    func subsecondStartsYieldDistinctIds() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8.0,
            dayEndHour24: 18.0,
            bufferMinutes: 0
        )
        let startA = makeUTCDate(hour: 9).addingTimeInterval(0.25)
        let startB = makeUTCDate(hour: 9).addingTimeInterval(0.75)
        let busyA = try [
            CalendarBusyWindow(id: "a", calendarId: "work", startDate: makeUTCDate(hour: 8), endDate: startA),
        ]
        let busyB = try [
            CalendarBusyWindow(id: "b", calendarId: "work", startDate: makeUTCDate(hour: 8), endDate: startB),
        ]

        let blockA = try #require(planner.recommendGymSlot(request: request, busyWindows: busyA).block)
        let blockB = try #require(planner.recommendGymSlot(request: request, busyWindows: busyB).block)
        #expect(blockA.startDate == startA)
        #expect(blockB.startDate == startB)
        #expect(blockA.id != blockB.id)
    }

    @Test("AC-2: Microsecond representable starts do not collapse to the same block ID")
    func microsecondStartsYieldDistinctIds() throws {
        let planner = CalendarSlotPlanner()
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 8,
            dayEndHour24: 18,
            bufferMinutes: 0
        )
        let startA = makeUTCDate(hour: 9)
        let startB = startA.addingTimeInterval(0.000119)
        let busyA = try [
            CalendarBusyWindow(
                id: "a",
                calendarId: "work",
                startDate: makeUTCDate(hour: 8),
                endDate: startA
            ),
        ]
        let busyB = try [
            CalendarBusyWindow(
                id: "b",
                calendarId: "work",
                startDate: makeUTCDate(hour: 8),
                endDate: startB
            ),
        ]

        let blockA = try #require(planner.recommendGymSlot(request: request, busyWindows: busyA).block)
        let blockB = try #require(planner.recommendGymSlot(request: request, busyWindows: busyB).block)
        #expect(blockA.startDate == startA)
        #expect(blockB.startDate == startB)
        #expect(blockA.id != blockB.id)
    }
}
