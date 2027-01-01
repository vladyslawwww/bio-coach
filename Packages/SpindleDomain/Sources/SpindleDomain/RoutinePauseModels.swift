public import Foundation

/// Whole days off from the routine. Paused days never break a streak and send no reminders.
public struct RoutinePause: Codable, Equatable, Sendable {
    public let firstDay: Date
    public let lastDay: Date

    public init(firstDay: Date, lastDay: Date) throws {
        guard firstDay <= lastDay else { throw DomainValidationError.invalidRoutinePauseRange }
        self.firstDay = firstDay
        self.lastDay = lastDay
    }

    public func covers(_ date: Date, calendar: Calendar) -> Bool {
        let day = calendar.startOfDay(for: date)
        return day >= calendar.startOfDay(for: firstDay) && day <= calendar.startOfDay(for: lastDay)
    }
}

public extension [RoutinePause] {
    /// Adds a pause, joined with any it overlaps. Other pauses stay.
    func adding(_ pause: RoutinePause, calendar: Calendar) throws -> [RoutinePause] {
        let overlapping = filter {
            $0.covers(pause.firstDay, calendar: calendar) || $0.covers(pause.lastDay, calendar: calendar)
                || pause.covers($0.firstDay, calendar: calendar)
        }
        let joined = overlapping + [pause]
        let firstDay = joined.map(\.firstDay).min() ?? pause.firstDay
        let lastDay = joined.map(\.lastDay).max() ?? pause.lastDay
        return try (filter { !overlapping.contains($0) } + [RoutinePause(
            firstDay: firstDay,
            lastDay: lastDay
        )])
        .sorted { $0.firstDay < $1.firstDay }
    }

    /// Ends whatever covers `date` or starts later. Days already spent paused stay paused.
    func resuming(on date: Date, calendar: Calendar) -> [RoutinePause] {
        let today = calendar.startOfDay(for: date)
        return compactMap { pause in
            guard calendar.startOfDay(for: pause.firstDay) < today else { return nil }
            guard
                pause.covers(date, calendar: calendar),
                let yesterday = calendar.date(byAdding: .day, value: -1, to: today)
            else { return pause }
            do {
                return try RoutinePause(firstDay: pause.firstDay, lastDay: yesterday)
            } catch { return nil }
        }
    }
}

/// Spots a holiday or trip in the calendar that Coach can offer to pause for.
public enum TripDetector {
    public static func trip(in windows: [CalendarBusyWindow], after now: Date) -> DateInterval? {
        let keywords = ["holiday", "vacation", "travel", "trip", "away"]
        let trips = windows.filter { window in
            let title = window.title.localizedLowercase
            let isLong = window.isAllDay || window.durationMinutes >= 12 * 60
            return window.endDate > now && isLong && keywords.contains(where: title.contains)
        }
        guard
            let start = trips.map(\.startDate).min(),
            let end = trips.map(\.endDate).max() else { return nil }
        return DateInterval(start: max(now, start), end: end)
    }
}
