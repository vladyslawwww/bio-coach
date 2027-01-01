public import Foundation

/// When to remind on one weekday, so no reminder lands on a paused day even while the app stays closed.
public enum WeeklyReminder: Equatable, Sendable {
    case everyWeek
    case once(Date)

    /// Repeats while the next two dates are free of pauses. Otherwise picks the first free date.
    public init?(weekday: Int, hour: Int, pauses: [RoutinePause], after now: Date, calendar: Calendar) {
        let time = DateComponents(hour: hour, minute: 0, weekday: weekday)
        func next(after date: Date) -> Date? {
            calendar.nextDate(after: date, matching: time, matchingPolicy: .nextTime)
        }
        func isPaused(_ date: Date) -> Bool {
            pauses.contains { $0.covers(date, calendar: calendar) }
        }
        guard let first = next(after: now), let second = next(after: first) else { return nil }
        guard isPaused(first) || isPaused(second) else {
            self = .everyWeek
            return
        }
        var date = first
        while isPaused(date) {
            guard let later = next(after: date) else { return nil }
            date = later
        }
        self = .once(date)
    }
}
