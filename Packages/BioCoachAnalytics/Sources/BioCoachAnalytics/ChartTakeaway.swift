public import Foundation

/// States a chart's trend in one plain sentence, so nobody has to read the shape to get the point.
public enum ChartTakeaway {
    /// From this many readings on, averages replace single readings so one odd day cannot decide the trend.
    private static let averagingMinimum = 6
    private static let steadyFraction = 0.01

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
        let start = averaged ? mean(readings.prefix(window)) : first
        let end = averaged ? mean(readings.suffix(window)) : last
        let change = end - start
        let count = "\(readings.count) \(noun)s"

        guard change != 0, abs(change) >= abs(start) * steadyFraction else {
            return "Steady at about \(format.value(mean(readings[...]))) over \(count)."
        }
        let movement = "\(change.sign == .plus ? "Up" : "Down") \(format.change(abs(change)))"
        let from = format.value(start)
        let to = format.value(end)
        return averaged
            ? "\(movement): recent \(noun)s average \(to), earlier ones \(from)."
            : "\(movement) over \(count), from \(from) to \(to)."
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

        func value(_ value: Double) -> String {
            let isSuffix = unit.isEmpty || unit == "%" || unit.hasPrefix("/")
            return number(value) + (isSuffix ? unit : " \(unit)")
        }

        func change(_ value: Double) -> String {
            if unit == "%" {
                return "\(number(value)) points"
            }
            return unit.isEmpty || unit.hasPrefix("/") ? number(value) : "\(number(value)) \(unit)"
        }

        private func number(_ value: Double) -> String {
            value.formatted(
                .number.precision(.fractionLength(0 ... digits)).rounded(rule: .toNearestOrAwayFromZero)
                    .locale(locale)
            )
        }
    }
}
