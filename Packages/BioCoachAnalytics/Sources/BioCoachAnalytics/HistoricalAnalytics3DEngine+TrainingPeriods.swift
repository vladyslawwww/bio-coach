public import Foundation

extension HistoricalAnalytics3DEngine {
    /// Where whole training days or weeks start. A first week that the range cuts into and the period
    /// still running are left out, because their totals are too low to compare.
    public static func wholeTrainingPeriods(
        range: AnalyticsTimeRange,
        referenceDate: Date,
        calendar: Calendar
    ) -> Range<Date> {
        let daily = range == .week
        let running = bucketStart(for: referenceDate, daily: daily, calendar: calendar)
        guard let cutoff = range.cutoffDate(from: referenceDate, calendar: calendar) else {
            return .distantPast ..< running
        }
        var first = bucketStart(for: cutoff, daily: daily, calendar: calendar)
        if first < cutoff {
            // Adding a week keeps the hour, which clock changes can move off the start of the week.
            let next = calendar.date(byAdding: .weekOfYear, value: 1, to: first) ?? cutoff
            first = bucketStart(for: next, daily: daily, calendar: calendar)
        }
        return min(first, running) ..< running
    }

    static func bucketStart(for date: Date, daily: Bool, calendar: Calendar) -> Date {
        if daily {
            return calendar.startOfDay(for: date)
        }
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return calendar.date(from: components) ?? calendar.startOfDay(for: date)
    }
}
