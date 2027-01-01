import Foundation

/// A quantity printed on a label.
struct LabelAmount: Equatable, Sendable {
    enum Unit: String, Sendable {
        case grams = "g"
        case milligrams = "mg"
        case micrograms = "µg"
        case internationalUnits = "IU"
    }

    let value: Double
    let unit: Unit

    /// Micrograms, so 1 g and 1000 mg compare equal. Nil for international units, which differ per vitamin.
    var micrograms: Double? {
        switch unit {
        case .grams: value * 1_000_000
        case .milligrams: value * 1000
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

    /// Every amount in text that went through `LabelText.folded`.
    static func all(in text: String) -> [Self] {
        let spellings = units.map { NSRegularExpression.escapedPattern(for: $0.spelling) }
            .joined(separator: "|")
        // A number glued to a letter belongs to a name such as B12.
        let number = #"(?<![\p{L}\d.,-])(\d{1,3}(?: \d{3})+|\d+(?:[.,]\d+)*)"#
        return LabelText.matches(#"\#(number)\s?(\#(spellings))(?!\p{L})"#, in: text).compactMap { groups in
            guard let unit = units.first(where: { $0.spelling == groups[2] })?.unit else { return nil }
            return value(groups[1], unit: unit).map { Self(value: $0, unit: unit) }
        }
    }

    /// "4,000 IU" is four thousand and "0,125 mg" is an eighth. "1,000 g" could be either, so it is refused.
    private static func value(_ digits: String, unit: Unit) -> Double? {
        let parts = digits.split(whereSeparator: { $0 == "," || $0 == "." || $0 == " " })
        guard parts.count > 1, !digits.contains(" ") else { return Double(parts.joined()) }
        let looksGrouped = parts[0] != "0" && parts.dropFirst().allSatisfy { $0.count == 3 }
        if looksGrouped {
            return unit == .grams ? nil : Double(parts.joined())
        }
        return parts.count == 2 ? Double(parts.joined(separator: ".")) : nil
    }
}
