public import Foundation

/// States a chart's trend in one plain sentence, so nobody has to read the shape to get the point.
public enum ChartTakeaway {
    /// From this many readings on, averages replace single readings so one odd day cannot decide the trend.
    private static let averagingMinimum = 6
    /// Smaller changes than this share of the starting value do not count as a trend.
    private static let trendFraction = 0.005
    /// Readings spread wider than this share of their average are not called steady.
    private static let steadySpreadFraction = 0.05

    /// - Parameters:
    ///   - values: Readings in time order. Non-finite readings are ignored.
    ///   - noun: What one reading is, in the singular, such as "session" or "day".
    /// - Returns: `nil` when there is nothing to describe.
    public static func sentence(
        values: [Double],
        unit: String,
        noun: String,
        locale: Locale = .current
    ) -> String? {
        let readings = values.filter(\.isFinite)
        guard let first = readings.first, let last = readings.last else { return nil }
        let format = Format(unit: unit, digits: digits(for: readings), locale: locale)
        guard readings.count > 1 else { return "One \(noun) so far: \(format.value(first))." }

        let averaged = readings.count >= averagingMinimum
        let window = readings.count / 3
        // Rounded before comparing, so the change always matches the two numbers shown.
        let start = format.rounded(averaged ? mean(readings.prefix(window)) : first)
        let end = format.rounded(averaged ? mean(readings.suffix(window)) : last)
        let change = end - start

        // The tolerance keeps 60 to 60.3 a trend: in binary that change is a hair under 0.3.
        guard change != 0, abs(change) >= abs(start) * (trendFraction - 1e-9) else {
            return withoutTrend(readings, noun: noun, format: format)
        }
        let movement = "\(change.sign == .plus ? "Up" : "Down") \(format.change(abs(change)))"
        let from = format.value(start)
        let to = format.value(end)
        return averaged
            ? "\(movement): recent \(noun)s average \(to), earlier ones \(from)."
            : "\(movement) over \(readings.count) \(noun)s, from \(from) to \(to)."
    }

    private static func withoutTrend(_ readings: [Double], noun: String, format: Format) -> String {
        let average = mean(readings[...])
        let low = readings.min() ?? average
        let high = readings.max() ?? average
        let count = "\(readings.count) \(noun)s"
        guard high - low > abs(average) * steadySpreadFraction, format.value(low) != format.value(high) else {
            return "Steady at about \(format.value(average)) over \(count)."
        }
        return "No clear trend over \(count), between \(format.value(low)) and \(format.value(high))."
    }

    /// One reading with its unit, in the same style as the sentence.
    public static func reading(_ value: Double, unit: String, locale: Locale = .current) -> String {
        Format(unit: unit, digits: digits(for: [value]), locale: locale).value(value)
    }

    /// Decimals are noise on thousands, for the readings and for the change between them.
    private static func digits(for readings: [Double]) -> Int {
        readings.contains { abs($0) >= 1000 } ? 0 : 1
    }

    private static func mean(_ values: ArraySlice<Double>) -> Double {
        values.reduce(0, +) / Double(max(1, values.count))
    }

    private struct Format {
        let unit: String
        let digits: Int
        let locale: Locale

        func rounded(_ value: Double) -> Double {
            digits == 0 ? value.rounded() : (value * 10).rounded() / 10
        }

        func value(_ value: Double) -> String {
            let isSuffix = unit.isEmpty || unit == "%" || unit.hasPrefix("/")
            return number(value) + (isSuffix ? unit : " \(name(for: value))")
        }

        func change(_ value: Double) -> String {
            if unit == "%" {
                return "\(number(value)) points"
            }
            let isBare = unit.isEmpty || unit.hasPrefix("/")
            return isBare ? number(value) : "\(number(value)) \(name(for: value))"
        }

        private func name(for value: Double) -> String {
            let isOne = abs(rounded(value)) == 1
            return isOne && ["sets", "steps"].contains(unit) ? String(unit.dropLast()) : unit
        }

        private func number(_ value: Double) -> String {
            value.formatted(
                .number.precision(.fractionLength(0 ... digits)).rounded(rule: .toNearestOrAwayFromZero)
                    .locale(locale)
            )
        }
    }
}
