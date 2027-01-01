import Foundation
import SpindleDomain
import Testing

@Suite("When a supplement is usually taken")
struct UsualSupplementTimeTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func date(day: Int, minute: Int) -> Date {
        Date(timeIntervalSince1970: 1_772_323_200 + Double(day - 1) * 86400 + Double(minute) * 60)
    }

    /// The usual minute for a supplement planned at 8:00, from `(day, minute)` logs, on `today`.
    private func usual(_ logs: [(day: Int, minute: Int)], today: Int = 10) throws -> Int? {
        let schedule = try SupplementSchedule(
            name: "Creatine", amount: "5", unit: "g", scheduledMinuteOfDay: 480
        )
        let taken = try logs.map {
            try SupplementIntakeLog(
                scheduleID: schedule.id,
                scheduleName: schedule.name,
                amount: schedule.amount,
                unit: schedule.unit,
                loggedAt: date(day: $0.day, minute: $0.minute)
            )
        }
        return WellnessRoutineSnapshot(supplements: [schedule], supplementLogs: taken)
            .usualMinute(for: schedule, asOf: date(day: today, minute: 720), calendar: calendar)
    }

    @Test("Three steady days at least an hour from the plan give the usual time")
    func steadyShift() throws {
        #expect(try usual([(1, 630), (2, 630), (3, 630)]) == 630)
        #expect(try usual([(1, 540), (2, 540), (3, 540)]) == 540)
        #expect(try usual([(1, 420), (2, 420), (3, 420)]) == 420)
    }

    @Test("A shift under an hour, or under three days, is not a habit yet")
    func weakEvidence() throws {
        #expect(try usual([(1, 539), (2, 539), (3, 539)]) == nil)
        #expect(try usual([(1, 630), (2, 630)]) == nil)
        #expect(try usual([]) == nil)
    }

    @Test("Three in four days must fall within 30 minutes")
    func steadinessBoundary() throws {
        #expect(try usual([(1, 510), (2, 540), (3, 540), (4, 840)]) == 540)
        #expect(try usual([(1, 509), (2, 540), (3, 540), (4, 840)]) == nil)
    }

    @Test("Only the last log of each day counts, in any order")
    func lastLogOfDay() throws {
        let logs = (1 ... 3).flatMap { [(day: $0, minute: 1080), (day: $0, minute: 540)] }
        #expect(try usual(logs) == 1080)
        #expect(try usual(logs.reversed()) == 1080)
    }

    @Test("Logs older than 30 days, and logs after now, are ignored")
    func window() throws {
        let logs = [(day: 1, minute: 720), (day: 2, minute: 720), (day: 3, minute: 720)]
        #expect(try usual(logs, today: 31) == 720)
        #expect(try usual(logs, today: 32) == nil)
        #expect(try usual(logs, today: 2) == nil)
    }

    @Test("A log made this moment counts, and one 30 minutes early is as steady as one 30 minutes late")
    func inclusiveEdges() throws {
        #expect(try usual([(1, 720), (2, 720), (3, 720)], today: 3) == 720)
        #expect(try usual([(1, 570), (2, 540), (3, 540), (4, 300)]) == 540)
        #expect(try usual([(1, 571), (2, 540), (3, 540), (4, 300)]) == nil)
    }
}
