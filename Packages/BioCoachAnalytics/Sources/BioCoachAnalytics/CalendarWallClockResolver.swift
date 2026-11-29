import Foundation

/// Pure DST-safe wall-clock time resolver for calendar planning windows.
enum CalendarWallClockResolver {
    static func makeCalendar(timeZoneIdentifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneIdentifier)
            ?? TimeZone(secondsFromGMT: 0)
            ?? TimeZone.gmt
        return calendar
    }

    static func resolveLocalTime(
        hour: Int,
        minute: Int,
        on targetDate: Date,
        timeZoneIdentifier: String
    ) -> Date {
        let calendar = makeCalendar(timeZoneIdentifier: timeZoneIdentifier)
        let clampedHour = min(max(0, hour), 24)
        let clampedMinute = min(max(0, minute), 59)
        if clampedHour == 24 {
            return nextDayStart(for: targetDate, calendar: calendar)
        }
        return resolveComponents(
            hour: clampedHour,
            minute: clampedMinute,
            second: 0,
            on: targetDate,
            calendar: calendar
        )
    }

    static func resolveHour24(_ hour24: Double, on targetDate: Date, calendar: Calendar) -> Date {
        let totalSeconds = Int((hour24 * 3600.0).rounded())
        if totalSeconds >= 86400 {
            return nextDayStart(for: targetDate, calendar: calendar)
        }
        let hour = totalSeconds / 3600
        let minute = (totalSeconds % 3600) / 60
        let second = totalSeconds % 60
        return resolveComponents(
            hour: hour,
            minute: minute,
            second: second,
            on: targetDate,
            calendar: calendar
        )
    }

    private static func nextDayStart(for targetDate: Date, calendar: Calendar) -> Date {
        let startOfDay = calendar.startOfDay(for: targetDate)
        if let nextDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) {
            return calendar.startOfDay(for: nextDay)
        }
        return startOfDay.addingTimeInterval(86400)
    }

    static func resolveComponents(
        hour: Int,
        minute: Int,
        second: Int,
        on targetDate: Date,
        calendar: Calendar
    ) -> Date {
        let startOfDay = calendar.startOfDay(for: targetDate)
        if
            let resolved = calendar.date(
                bySettingHour: hour,
                minute: minute,
                second: second,
                of: startOfDay,
                matchingPolicy: .nextTime,
                repeatedTimePolicy: .first
            )
        {
            return resolved
        }
        return startOfDay
    }
}
