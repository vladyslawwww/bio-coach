import Foundation

extension ProgressMilestones {
    struct PaceWindow {
        let windowDays: Int
        let minDays: Int
        let minSpanDays: Int
        let maxRecencyDays: Int?
    }

    static let maxForecastDays = 1825.0
    private static let minSlopeThreshold = 0.001

    /// Date range from a daily progress rate. Unevenness widens only the later bound so slower weeks never
    /// pull the earlier date forward.
    static func dateRange(
        remaining: Double,
        dailyRate: Double,
        highMultiplier: Double,
        input: HistoricalAnalytics3DEngine.Input
    ) -> ClosedRange<Date>? {
        guard remaining > 0, dailyRate.isFinite, dailyRate > 0 else { return nil }
        let expectedDays = remaining / dailyRate
        guard expectedDays.isFinite, expectedDays <= maxForecastDays else { return nil }
        let lowDays = max(0, Int((expectedDays * 0.85).rounded(.down)))
        let highBound = max(1.15, min(1.4, highMultiplier))
        let highDays = max(lowDays + 1, Int((expectedDays * highBound).rounded(.up)))
        let calendar = input.calendar
        let today = calendar.startOfDay(for: input.referenceDate)
        guard
            let first = calendar.date(byAdding: .day, value: lowDays, to: today),
            let last = calendar.date(byAdding: .day, value: highDays, to: today)
        else { return nil }
        return first ... last
    }

    /// Recent daily rate for cumulative counters (workouts, steps, on-foot distance).
    static func cumulativeDateRange(
        dailyTotals: [Date: Double],
        remaining: Double,
        window: PaceWindow,
        input: HistoricalAnalytics3DEngine.Input
    ) -> ClosedRange<Date>? {
        let calendar = input.calendar
        let today = calendar.startOfDay(for: input.referenceDate)
        guard
            let windowStart = calendar.date(byAdding: .day, value: -(window.windowDays - 1), to: today),
            let earliestEver = dailyTotals.keys.min()
        else { return nil }
        let recent = dailyTotals.filter { $0.key >= windowStart && $0.key <= today && $0.value > 0 }
        guard recent.count >= window.minDays, let earliestRecent = recent.keys.min() else { return nil }
        let span = calendar.dateComponents([.day], from: earliestRecent, to: today).day ?? 0
        guard span >= window.minSpanDays else { return nil }

        let historySpan = (calendar.dateComponents([.day], from: earliestEver, to: today).day ?? 0) + 1
        let activeDays = Double(min(window.windowDays, max(window.minSpanDays, historySpan)))
        let dailyRate = recent.values.reduce(0, +) / activeDays
        let variation = weeklyVariation(
            recent: recent, activeDays: Int(activeDays), today: today, calendar: calendar
        )
        return dateRange(
            remaining: remaining,
            dailyRate: dailyRate,
            highMultiplier: 1.15 + min(0.2, variation * 0.2),
            input: input
        )
    }

    /// Recent daily rate from an observed trend (body goals and lifts).
    static func trendDateRange(
        dailyValues: [(day: Date, value: Double)],
        distanceToTarget: Double,
        increasing: Bool,
        window: PaceWindow,
        input: HistoricalAnalytics3DEngine.Input
    ) -> ClosedRange<Date>? {
        let calendar = input.calendar
        let today = calendar.startOfDay(for: input.referenceDate)
        guard let windowStart = calendar.date(byAdding: .day, value: -(window.windowDays - 1), to: today)
        else { return nil }
        let recent = dailyValues
            .filter { $0.day >= windowStart && $0.day <= today }
            .sorted { $0.day < $1.day }
        guard recent.count >= window.minDays, let first = recent.first, let last = recent.last
        else { return nil }
        let dataSpan = calendar.dateComponents([.day], from: first.day, to: last.day).day ?? 0
        guard dataSpan >= window.minSpanDays else { return nil }
        if let maxRecency = window.maxRecencyDays {
            let daysSinceLast = calendar.dateComponents([.day], from: last.day, to: today).day ?? 0
            guard daysSinceLast <= maxRecency else { return nil }
        }
        guard let rawSlope = linearSlope(points: recent, origin: first.day, calendar: calendar) else {
            return nil
        }
        let progressSlope = increasing ? rawSlope : -rawSlope
        guard progressSlope > minSlopeThreshold else { return nil }
        let fullSpan = calendar.dateComponents([.day], from: first.day, to: today).day ?? 0
        let effectiveSpan = max(dataSpan, fullSpan)
        let dilutedRate = progressSlope * (Double(dataSpan) / Double(max(1, effectiveSpan)))
        return dateRange(
            remaining: distanceToTarget,
            dailyRate: dilutedRate,
            highMultiplier: 1.25,
            input: input
        )
    }

    private static func linearSlope(
        points: [(day: Date, value: Double)],
        origin: Date,
        calendar: Calendar
    ) -> Double? {
        let coords = points.map { point -> (x: Double, y: Double) in
            let days = Double(calendar.dateComponents([.day], from: origin, to: point.day).day ?? 0)
            return (days, point.value)
        }
        let count = Double(coords.count)
        let meanX = coords.reduce(0) { $0 + $1.x } / count
        let meanY = coords.reduce(0) { $0 + $1.y } / count
        let numerator = coords.reduce(0) { $0 + ($1.x - meanX) * ($1.y - meanY) }
        let denominator = coords.reduce(0) { $0 + ($1.x - meanX) * ($1.x - meanX) }
        guard denominator > 0 else { return nil }
        return numerator / denominator
    }

    private static func weeklyVariation(
        recent: [Date: Double],
        activeDays: Int,
        today: Date,
        calendar: Calendar
    ) -> Double {
        let weeks = max(1, activeDays / 7)
        guard weeks >= 2 else { return 0 }
        var buckets = Array(repeating: 0.0, count: weeks)
        for (day, value) in recent {
            let offset = calendar.dateComponents([.day], from: day, to: today).day ?? 0
            let index = offset / 7
            if index >= 0, index < weeks {
                buckets[index] += value
            }
        }
        let mean = buckets.reduce(0, +) / Double(weeks)
        guard mean > 0 else { return 0 }
        let variance = buckets.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(weeks)
        return sqrt(variance) / mean
    }
}
