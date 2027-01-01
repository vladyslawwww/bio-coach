import Foundation
import SpindleDomain
import Testing

@Suite("Routine pauses")
struct RoutinePauseTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private func pause(_ first: Int, _ last: Int) throws -> RoutinePause {
        try RoutinePause(firstDay: day(first), lastDay: day(last))
    }

    private func day(_ offset: Int) -> Date {
        now + Double(offset) * 86400
    }

    private func covered(_ pauses: [RoutinePause]) -> [Int] {
        (-9 ... 9).filter { offset in pauses.contains { $0.covers(day(offset), calendar: calendar) } }
    }

    @Test("AC-2: a pause covers its first and last day in full, whatever the time of day")
    func coversWholeDays() throws {
        let pause = try pause(1, 3)
        #expect(covered([pause]) == [1, 2, 3])
        #expect(pause.covers(calendar.startOfDay(for: day(1)), calendar: calendar))
        #expect(!pause.covers(calendar.startOfDay(for: day(1)) - 1, calendar: calendar))
    }

    @Test("A one-day pause is allowed and a reversed one is refused")
    func validatesOrder() throws {
        #expect(try covered([pause(0, 0)]) == [0])
        #expect(throws: DomainValidationError.invalidRoutinePauseRange) { try pause(1, 0) }
    }

    @Test("AC-2: resuming today keeps days already spent paused and drops the rest")
    func resuming() throws {
        let pauses = try [pause(-8, -6), pause(-2, 2), pause(5, 6)]
        #expect(covered(pauses.resuming(on: now, calendar: calendar)) == [-8, -7, -6, -2, -1])
        #expect(try [pause(0, 2)].resuming(on: now, calendar: calendar).isEmpty)
    }

    @Test("Only the pause covering a date is reported")
    func snapshotPause() throws {
        let current = try pause(-1, 1)
        let snapshot = try WellnessRoutineSnapshot(routinePauses: [pause(-8, -6), current])
        #expect(snapshot.pause(on: now, calendar: calendar) == current)
        #expect(snapshot.pause(on: day(4), calendar: calendar) == nil)
        #expect(WellnessRoutineSnapshot().pause(on: now, calendar: calendar) == nil)
    }

    private func event(_ title: String, from start: Double, hours: Double, allDay: Bool = false)
        -> CalendarBusyWindow
    {
        let date = now + start * 3600
        return CalendarBusyWindow(
            id: title,
            calendarId: "c",
            title: title,
            startDate: date,
            endDate: date + hours * 3600,
            isAllDay: allDay
        )
    }

    @Test("AC-2: long travel and holiday events are found together, and finished ones are ignored")
    func findsTrips() {
        let trip = TripDetector.trip(in: [
            event("Travel home", from: -48, hours: 24, allDay: true),
            event("Family holiday", from: 24, hours: 72, allDay: true),
            event("Road TRIP", from: 90, hours: 12),
        ], after: now)
        #expect(trip == DateInterval(start: now + 24 * 3600, end: now + 102 * 3600))
    }

    @Test("A trip under way starts now")
    func currentTrip() {
        let trip = TripDetector.trip(in: [event("Vacation", from: -24, hours: 48, allDay: true)], after: now)
        #expect(trip == DateInterval(start: now, end: now + 24 * 3600))
    }

    @Test("Ordinary or short events are not trips")
    func ignoresOrdinaryEvents() {
        #expect(TripDetector.trip(in: [
            event("Project review", from: 1, hours: 24, allDay: true),
            event("Trip planning", from: 1, hours: 2),
        ], after: now) == nil)
    }
}
