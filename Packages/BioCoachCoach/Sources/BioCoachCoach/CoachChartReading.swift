public import Foundation

/// Bounds for numbers a model wrote. Swift Charts crashes on values far outside any real health data.
private enum CoachChartLimit {
    static let readings = 1000
    static let bars = 24
    static let magnitude = 1e9

    static func allows(_ values: [Double]) -> Bool {
        values.allSatisfy { $0.isFinite && abs($0) <= magnitude }
    }
}

/// One dated number in a chart Coach draws.
public struct CoachChartReading: Equatable, Sendable {
    public let date: Date
    public let value: Double

    /// Pairs dates (`2026-12-31`) with values in time order.
    /// - Returns: `nil` when the lists do not line up or any entry is unusable, because a chart with
    ///   silently dropped or shifted readings would mislead.
    public static func series(
        dates: [String],
        values: [Double],
        calendar: Calendar = .current
    ) -> [Self]? {
        guard
            !dates.isEmpty, dates.count == values.count, dates.count <= CoachChartLimit.readings,
            CoachChartLimit.allows(values)
        else { return nil }
        // Noon keeps a calendar day on its own date in every daylight saving change.
        let strategy = Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day()
        var readings: [Self] = []
        for (text, value) in zip(dates, values) {
            do {
                let day = try strategy.parse(text)
                // Parsing rolls 30 February over to March, which would plot a reading on the wrong day.
                guard strategy.format(day) == text else { return nil }
                let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day)
                readings.append(Self(date: noon ?? day, value: value))
            } catch {
                return nil
            }
        }
        return readings.sorted { $0.date < $1.date }
    }
}

/// One labelled amount in a comparison Coach draws.
public struct CoachChartBar: Equatable, Sendable {
    public let label: String
    public let value: Double
    /// Bar length relative to the largest amount, from 0 to 1.
    public let fraction: Double

    /// Pairs labels with amounts, in the order given.
    /// - Returns: `nil` when the lists do not line up, a label repeats, or an amount is negative or
    ///   not a number, because bar lengths would then mislead.
    public static func series(labels: [String], values: [Double]) -> [Self]? {
        guard
            !labels.isEmpty, labels.count == values.count, labels.count <= CoachChartLimit.bars,
            Set(labels).count == labels.count, CoachChartLimit.allows(values),
            values.allSatisfy({ $0 >= 0 }), let largest = values.max()
        else { return nil }
        return zip(labels, values).map { label, value in
            Self(label: label, value: value, fraction: largest > 0 ? value / largest : 0)
        }
    }
}
