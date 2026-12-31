import BioCoachDomain
import Foundation
import Testing

@Suite("Quiet hours")
struct QuietHoursTests {
    @Test("Quiet hours that end the same day hold a reminder until the end hour, and not past it")
    func daytimeQuietHoursEndOnTheHour() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        func at(_ hour: Int, _ minute: Int = 0) throws -> Date {
            try #require(calendar.date(from: DateComponents(
                year: 2027, month: 1, day: 16, hour: hour, minute: minute
            )))
        }
        let action = try RecoveryReminderAction(
            id: "walk", title: "Take a walk", priority: 1, usefulUntil: at(20)
        )
        func fireDate(at now: Date) -> Date? {
            RecoveryReminderPolicy.schedule(
                actions: [action],
                now: now,
                quietHours: RecoveryQuietHours(startHour: 9, endHour: 12),
                snoozedUntil: nil,
                calendar: calendar
            )?.fireDate
        }
        #expect(try fireDate(at: at(9)) == at(12))
        #expect(try fireDate(at: at(12, 30)) == at(12, 30))
    }
}
