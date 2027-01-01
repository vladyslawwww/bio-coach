import Foundation

/// What a supplement's label says. Anything the label does not state clearly is nil.
public struct SupplementLabel: Equatable, Sendable {
    public let name: String?
    public let brand: String?
    /// Dose per serving, formatted without a unit.
    public let amount: String?
    /// "g", "mg", "µg" or "IU".
    public let unit: String?
    /// Each substance with its amount, when the product has more than one.
    public let ingredients: [String]

    /// Nil when the text names no supplement.
    public init?(_ scan: LabelScan) {
        let rows = scan.rows.filter { $0.confidence >= Self.minimumConfidence }.map(LabelLine.init)
        guard let main = Self.mainSubstance(rows) else { return nil }
        name = main.name
        brand = SupplementSubstance.brands.first { brand in
            rows.contains { LabelText.contains(brand.pattern, in: $0.text) }
        }?.name
        let dose = Self.dose(of: main, in: rows)
        amount = dose.map(Self.formatted)
        unit = dose?.unit.rawValue
        let others = rows.flatMap(\.mentions).map(\.substance).reduce(into: [SupplementSubstance]()) {
            if !$0.contains($1) {
                $0.append($1)
            }
        }
        ingredients = others.count < 2 ? [] : others.compactMap { substance in
            Self.dose(of: substance, in: rows)
                .map { "\(substance.name) \(Self.formatted($0)) \($0.unit.rawValue)" }
        }
    }

    private static let minimumConfidence = 0.3
    /// More than this is the pack, not a serving.
    private static let largestServing = 60.0

    /// The product is named in the tallest text. A table of many substances in one size names none of them.
    private static func mainSubstance(_ rows: [LabelLine]) -> SupplementSubstance? {
        let named = rows.filter { !$0.mentions.isEmpty }
        guard let tallest = named.map(\.height).max() else { return nil }
        let prominent = named.filter { $0.height >= tallest * 0.85 }.flatMap(\.mentions).map(\.substance)
        if let multi = prominent.first(where: { $0.name == "Multivitamin" }) {
            return multi
        }
        let distinct = Set(prominent.map(\.name))
        return distinct.count <= 2 ? prominent.first : nil
    }

    private static func dose(of substance: SupplementSubstance, in rows: [LabelLine]) -> LabelAmount? {
        let beside = rows.filter { !$0.describesPack }.flatMap { $0.amounts(of: substance) }.filter(isServing)
        if !beside.isEmpty {
            return agreed(beside)
        }
        // One named substance: an amount per serving or capsule is its dose.
        guard Set(rows.flatMap(\.mentions).map(\.substance.name)).count == 1 else { return nil }
        let perServing = rows.filter { $0.describesServing && !$0.describesPack }
            .flatMap { LabelAmount.all(in: $0.text) }
            .filter { isServing($0) && ($0.unit != .grams || substance.isDosedByWeight) }
        return agreed(perServing)
    }

    private static func isServing(_ amount: LabelAmount) -> Bool {
        amount.value > 0 && (amount.unit != .grams || amount.value <= largestServing)
    }

    /// The one dose every mention states, or nil when they differ. International units win over the same dose
    /// by weight.
    private static func agreed(_ amounts: [LabelAmount]) -> LabelAmount? {
        let units = amounts.filter { $0.unit == .internationalUnits }
        if let first = units.first {
            return units.allSatisfy { $0 == first } ? first : nil
        }
        guard let first = amounts.first else { return nil }
        return amounts.allSatisfy { $0.micrograms == first.micrograms } ? first : nil
    }

    private static func formatted(_ amount: LabelAmount) -> String {
        amount.value.formatted(.number.grouping(.never).precision(.fractionLength(0 ... 3)).locale(Locale(
            identifier: "en_US_POSIX"
        )))
    }
}

/// A row prepared for matching.
private struct LabelLine {
    let text: String
    let height: Double
    let mentions: [SupplementSubstance.Mention]

    init(_ row: LabelScan.Row) {
        text = LabelText.folded(row.text)
        height = row.height
        mentions = SupplementSubstance.mentions(in: text)
    }

    /// Net weight and values per 100 g are not a dose.
    var describesPack: Bool {
        LabelText.contains(
            #"(?<!\p{L})(net|netto|masa|нетто|маса)(?!\p{L})|100 ?(g|г|ml|мл)(?!\p{L})"#,
            in: text
        )
    }

    var describesServing: Bool {
        LabelText.contains(
            #"serving|porcj|порці|tablet|таблет|kaps|caps|капсул|dawk|dose|доз|scoop|miark|мірн|softgel"#,
            in: text
        )
    }

    /// Amounts printed after the substance, or before it when the row names nothing else.
    func amounts(of substance: SupplementSubstance) -> [LabelAmount] {
        mentions.indices.filter { mentions[$0].substance == substance }.flatMap { index in
            let end = index + 1 < mentions.count ? mentions[index + 1].range.lowerBound : text.endIndex
            let after = LabelAmount.all(in: String(text[mentions[index].range.upperBound ..< end]))
            guard after.isEmpty, mentions.count == 1 else { return after }
            return LabelAmount.all(in: String(text[..<mentions[index].range.lowerBound]))
        }
    }
}
