import Foundation

extension ProgressMilestones {
    struct PaceWindow {
        let windowDays: Int
        let minDays: Int
        let minSpanDays: Int
        let maxRecencyDays: Int?
    }

    static let maxForecastDays = 1825.0

    /// Date range from a daily progress rate. Unevenness widens only the later bound so slower weeks never
    /// pull the earlier date forward.
    static func dateRange(
        remaining: Double,
        dailyRate: Double,
        highMultiplier: Double,
        input: HistoricalAnalytics3DEngine.Input
    ) -> ClosedRange<Date>? {
        guard remaining > 0 else { // mutant-equivalent: callers guard remaining > 0
            return nil
        }
        guard dailyRate.isFinite, dailyRate > 0 else { // mutant-equivalent: zero rate gives infinity
            return nil
        }
        let expectedDays = remaining / dailyRate
        let highBound = max(1.15, min(1.4, highMultiplier))
        guard expectedDays.isFinite, expectedDays * highBound <= maxForecastDays else { return nil }
        let lowDays = max(0, Int((expectedDays * 0.85).rounded(.down)))
        let highDays = Int((expectedDays * highBound).rounded(.up))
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
        guard
            recent.count >= window.minDays,
            let earliestRecent = recent.keys.min(),
            let latestRecent = recent.keys.max()
        else { return nil }
        if let maxRecency = window.maxRecencyDays {
            let idleDays = calendar.dateComponents([.day], from: latestRecent, to: today).day ?? 0
            guard idleDays <= maxRecency else { return nil }
        }
        let span = calendar.dateComponents([.day], from: earliestRecent, to: latestRecent).day ?? 0
        guard span >= window.minSpanDays else { return nil }

        let historySpan = (calendar.dateComponents([.day], from: earliestEver, to: today).day ?? 0) + 1
        let activeDays = min(window.windowDays, max(window.minSpanDays, historySpan))
        let buckets = weeklyBuckets(recent: recent, activeDays: activeDays, today: today, calendar: calendar)
        let dailyRate = weightedDailyRate(buckets: buckets, activeDays: activeDays)
        let variation = weeklyVariation(buckets: buckets)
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
        guard
            !isRecentlyStalled(recent: recent, increasing: increasing, today: today, calendar: calendar),
            let rawSlope = linearSlope(points: recent, origin: first.day, calendar: calendar)
        else { return nil }
        let progressSlope = increasing ? rawSlope : -rawSlope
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

    /// Four flat or reversed recent weeks leave the estimate open instead of projecting an old drop.
    private static func isRecentlyStalled(
        recent: [(day: Date, value: Double)],
        increasing: Bool,
        today: Date,
        calendar: Calendar
    ) -> Bool {
        guard let stallStart = calendar.date(byAdding: .day, value: -28, to: today) else { return false }
        let tail = recent.filter { $0.day >= stallStart }
        guard tail.count >= 2, let first = tail.first, let last = tail.last else { return false }
        let tailSpan = calendar.dateComponents([.day], from: first.day, to: last.day).day ?? 0
        guard tailSpan >= 21, let tailSlope = linearSlope(points: tail, origin: first.day, calendar: calendar)
        else { return false }
        let tailProgress = increasing ? tailSlope : -tailSlope
        return tailProgress <= 0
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
        let numerator = coords.reduce(0) { $0 + ($1.x - meanX) * $1.y }
        let denominator = coords.reduce(0) { $0 + ($1.x - meanX) * ($1.x - meanX) }
        guard denominator > 0 else { // mutant-equivalent: minSpanDays >= 7 ensures distinct x values
            return nil
        }
        return numerator / denominator
    }

    private static func weeklyBuckets(
        recent: [Date: Double],
        activeDays: Int,
        today: Date,
        calendar: Calendar
    ) -> [Double] {
        let weeks = max(1, (activeDays + 6) / 7)
        var buckets = Array(repeating: 0.0, count: weeks)
        for (day, value) in recent {
            let offset = calendar.dateComponents([.day], from: day, to: today).day ?? 0
            let index = offset / 7
            if index >= 0, index < weeks {
                buckets[index] += value
            }
        }
        return buckets
    }

    /// Linearly decaying weekly weights so any recent slowdown moves dates out, even within one month.
    private static func weightedDailyRate(buckets: [Double], activeDays: Int) -> Double {
        let weeks = buckets.count
        guard weeks >= 2 else { return buckets.reduce(0, +) / Double(activeDays) }
        var weightedSum = 0.0
        var weightDays = 0.0
        for index in 0 ..< weeks {
            let daysInBucket = index == weeks - 1 ? Double(activeDays - index * 7) : 7.0
            let weight = Double(weeks - index)
            weightedSum += buckets[index] * weight
            weightDays += daysInBucket * weight
        }
        return weightedSum / weightDays
    }

    private static func weeklyVariation(buckets: [Double]) -> Double {
        guard buckets.count >= 2 else { // mutant-equivalent: activeDays >= 8 gives at least 2 week buckets
            return 0
        }
        let weeks = Double(buckets.count)
        let mean = buckets.reduce(0, +) / weeks
        guard mean > 0 else { // mutant-equivalent: recent entries have positive totals so mean > 0
            return 0
        }
        let variance = buckets.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / weeks
        return sqrt(variance) / mean
    }
}
