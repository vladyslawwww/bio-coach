import Foundation

/// A quantity printed on a label.
struct LabelAmount: Equatable, Sendable {
    enum Unit: String, Sendable {
        case grams = "g"
        case milligrams = "mg"
        case micrograms = "µg"
        case internationalUnits = "IU"
    }

    /// Nil when the digits can be read in two ways.
    let value: Double?
    let unit: Unit

    /// Micrograms, so 1 g and 1000 mg compare equal. Nil for international units, which differ per vitamin.
    var micrograms: Double? {
        switch unit {
        case .grams: value.map { $0 * 1_000_000 }
        case .milligrams: value.map { $0 * 1000 }
        case .micrograms: value
        case .internationalUnits: nil
        }
    }

    private static let units: [(spelling: String, unit: Unit)] = [
        ("мкг", .micrograms), ("mcg", .micrograms), ("μg", .micrograms), ("ug", .micrograms),
        ("мг", .milligrams), ("mg", .milligrams),
        ("i.u.", .internationalUnits), ("iu", .internationalUnits), ("j.m.", .internationalUnits),
        ("jm", .internationalUnits), ("j.m", .internationalUnits), ("м.о.", .internationalUnits),
        ("мо", .internationalUnits), ("ме", .internationalUnits),
        ("g", .grams), ("г", .grams),
    ]

    /// A whole numeric expression and its unit. A number glued to a letter belongs to a name such as B12.
    private static let pattern: String = {
        let spellings = units.map { NSRegularExpression.escapedPattern(for: $0.spelling) }
            .joined(separator: "|")
        let plain = #"\d{1,3}(?: \d{3})+(?:[.,]\d+)?|\d+(?:[.,]\d+)*"#
        // Ranges, fractions, products and apostrophes that group thousands.
        let joined = #"(?:\#(plain))(?: ?[-–—−~/×x*'’‘ʼ´`] ?(?:\#(plain)))+"#
        return #"(?<![\p{L}\d.,-])(\#(joined)|\#(plain))\s?(\#(spellings))(?!\p{L})"#
    }()

    /// Every amount in text that went through `LabelText.folded`.
    static func all(in text: String) -> [Self] {
        LabelText.matches(pattern, in: text).compactMap { groups in
            guard let unit = units.first(where: { $0.spelling == groups[2] })?.unit else { return nil }
            return Self(value: value(groups[1], unit: unit), unit: unit)
        }
    }

    static func removingAll(from text: String) -> String {
        text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
    }

    /// The text without amounts smaller than a gram, which are never the weight of a serving.
    static func removingSmall(from text: String) -> String {
        LabelText.ranges(pattern, in: text).reversed().reduce(into: text) { result, groups in
            guard
                let whole = groups[0], let unit = groups[2],
                !["g", "г"].contains(text[unit]) else { return }
            result.replaceSubrange(whole, with: ";")
        }
    }

    /// "4,000 IU" is four thousand and "0,125 mg" is an eighth. "1,400 mg" is either, depending on the
    /// country.
    private static func value(_ printed: String, unit: Unit) -> Double? {
        let digits = printed.replacingOccurrences(
            of: #"(?<=\d)['’‘ʼ´`](?=\d{3}(?!\d))"#, with: " ", options: .regularExpression
        )
        guard digits.allSatisfy({ $0.isNumber || " .,".contains($0) }) else { return nil }
        let hasSpaces = digits.contains(" ")
        let number = digits.filter { $0 != " " }
        let parts = number.split(whereSeparator: { $0 == "," || $0 == "." }).map(String.init)
        let separators = number.filter { $0 == "," || $0 == "." }
        guard let first = parts.first, let last = parts.last, let mark = separators.first else {
            return Double(number)
        }
        let decimal = Double(parts.dropLast().joined() + "." + last)
        if parts.count == 2 {
            if hasSpaces || first == "0" || last.count != 3 {
                return decimal
            }
            return unit == .internationalUnits ? Double(parts.joined()) : nil
        }
        // "1,000,000" and "1.000,5".
        guard parts.dropFirst().dropLast().allSatisfy({ $0.count == 3 }) else { return nil }
        if separators.allSatisfy({ $0 == mark }) {
            return last.count == 3 ? Double(parts.joined()) : nil
        }
        return separators.dropLast().allSatisfy { $0 == mark } ? decimal : nil
    }
}
