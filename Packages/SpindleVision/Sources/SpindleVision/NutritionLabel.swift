import Foundation

/// The nutrition table on a pack, for 100 g or 100 ml. Anything the photo does not show clearly is left out.
public struct NutritionLabel: Equatable, Sendable {
    public enum Basis: Equatable, Sendable {
        case grams
        case milliliters
    }

    public enum Field: CaseIterable, Sendable {
        case energyKcal
        case fat, saturates, carbs, sugars, fiber, protein, salt
    }

    public let basis: Basis
    /// Energy in kcal and everything else in grams.
    public let values: [Field: Double]

    /// Nil without a column per 100 g or 100 ml, because a serving's numbers would be wrong for any other
    /// amount.
    public init?(_ scan: LabelScan) {
        let rows = scan.rows.filter { $0.confidence >= 0.3 }.map { NutritionRow(LabelText.folded($0.text)) }
        guard
            let start = rows.firstIndex(where: \.statesEnergy),
            let columns = rows[...start].reversed().lazy.compactMap(NutritionColumns.init).first
            ?? rows[start...].lazy.compactMap(NutritionColumns.init).first
        else { return nil }
        var found: [Field: Set<Double>] = [:]
        for index in rows.indices.dropFirst(start) {
            let next = index + 1 < rows.count ? rows[index + 1].beforeFirstMention : ""
            for (field, text) in rows[index].statements(continuedBy: next) {
                if let value = columns.value(of: field, in: text) {
                    found[field, default: []].insert(value)
                }
            }
        }
        // A label in several languages repeats its numbers. Numbers that differ cannot both be right.
        let agreed = found.compactMapValues { $0.count == 1 ? $0.first : nil }
        basis = columns.basis
        values = Self.plausible(agreed)
        if values.isEmpty {
            return nil
        }
    }

    /// Drops what cannot be true for 100 g, which is usually a lost decimal comma.
    private static func plausible(_ values: [Field: Double]) -> [Field: Double] {
        var kept = values.filter { $0.key == .energyKcal ? $0.value <= 910 : $0.value <= 100 }
        for (part, whole) in [(Field.saturates, Field.fat), (.sugars, .carbs)] {
            if let small = kept[part], let large = kept[whole], small > large {
                kept[part] = nil
                kept[whole] = nil
            }
        }
        let main = [Field.fat, .carbs, .protein]
        if main.compactMap({ kept[$0] }).reduce(0, +) > 105 {
            main.forEach { kept[$0] = nil }
        }
        return kept
    }
}

/// Which printed column is the one for 100 g or 100 ml.
private struct NutritionColumns {
    let basis: NutritionLabel.Basis
    private let index: Int
    private let count: Int

    init?(_ row: NutritionRow) {
        let amount = #"(?<![\d.,])\d+(?:[.,]\d+)? ?(?:g|ml|г|мл)(?!\p{L})"#
        let serving = #"(?:porcj|serving|portion|порці)\p{L}*(?: ?\(?\#(amount))?"#
        let columns = LabelText.matches("\(serving)|\(amount)", in: row.heading).map { $0[0] }
        let hundreds = columns.indices.filter {
            LabelText.contains(#"(?<!\d)100 ?(?:g|ml|г|мл)$"#, in: columns[$0])
        }
        guard hundreds.count == 1 else { return nil }
        index = hundreds[0]
        count = columns.count
        basis = columns[index].hasSuffix("l") || columns[index].hasSuffix("л") ? .milliliters : .grams
    }

    /// Nil when the text has more or fewer numbers than the table has columns.
    func value(of field: NutritionLabel.Field, in text: String) -> Double? {
        let numbers = field == .energyKcal ? Self.energies(in: text) : Self.weights(in: text)
        return numbers.count == count ? numbers[index] : nil
    }

    private static func energies(in text: String) -> [Double?] {
        // "1500 kJ / 358 kcal", or "(kJ/kcal) 1500/358" with the units in front.
        let number = #"(?<![\p{L}\d.,])(\d{1,2} \d{3}|\d+(?:[.,]\d{1,2})?)"#
        let kilocalories = LabelText.matches("\(number) ?(?:kcal|ккал)", in: text)
        if !kilocalories.isEmpty {
            return kilocalories.map { self.number($0[1]) }
        }
        let pairs = LabelText.matches(#"\#(number) ?/ ?(\d+)(?![\p{L}\d])"#, in: text)
        if !pairs.isEmpty, LabelText.contains("k[jJ] ?/ ?kcal|кдж ?/ ?ккал", in: text) {
            return pairs.map { self.number($0[2]) }
        }
        return LabelText.matches("\(number) ?(?:kj|кдж)", in: text)
            .map { self.number($0[1]).map { ($0 / 4.184).rounded() } }
    }

    private static func weights(in text: String) -> [Double?] {
        // "Fat (g) 1,2" and "Жири, г 1,2" state the unit once, in front.
        if LabelText.contains(#"^[^\d]*[(,\[] ?(g|г)(?!\p{L})"#, in: text) {
            return LabelText.matches(#"(?<![\p{L}\d.,])(\d+(?:[.,]\d+)?)(?![\d.,]| ?%)"#, in: text)
                .map { number($0[1]) }
        }
        return LabelAmount.all(in: text).filter { $0.unit != .internationalUnits }
            .map { $0.micrograms.map { $0 / 1_000_000 } }
    }

    private static func number(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: "."))
    }
}

/// One printed line, with the places where it names a nutrient.
private struct NutritionRow {
    private struct Mention {
        /// Nil for a nutrient that is recognised only so its number is not given to the one before it.
        let field: NutritionLabel.Field?
        let range: Range<String.Index>
    }

    private let text: String
    private let mentions: [Mention]

    /// Words after `LabelText.folded`, which also turns "й" into "и".
    private static let names: [(field: NutritionLabel.Field?, pattern: String)] = [
        (
            .energyKcal,
            "wartosc energetyczna|energia|energy|energie|brennwert|енергетична|енергія|калоріиність"
        ),
        (.fat, #"tluszcz(?:e|u)?(?!\p{L})|fat(?!\p{L})|fett(?!\p{L})|жир(?:и|ів)?(?!\p{L})"#),
        (.saturates, "nasycon|saturat|gesattigt|насичен"),
        (.carbs, "weglowodan|carbohydrate|kohlenhydrat|вуглевод"),
        (.sugars, "cukr|sugar|zucker|цукр|цукор"),
        (.fiber, "blonnik|fibre|fiber|ballaststoff|клітковин|харчові волокна"),
        (.protein, "bialk|protein|eiwei|білк|білок"),
        (.salt, #"(?:sol|salt|salz|сіль)(?!\p{L})"#),
        (nil, #"\p{L}*(?:nienasycon|unsaturat|ungesattigt|ненасичен)|poliol|polyol|starch|skrobi|крохмал"#),
        (nil, #"sod(?:ium)?(?!\p{L})|натріи|witamin|vitamin|вітамін|wapn|calcium|кальціи"#),
    ]

    init(_ text: String) {
        self.text = text
        mentions = Self.names.flatMap { name in
            LabelText.ranges(#"(?<!\p{L})(?:\#(name.pattern))"#, in: text).compactMap { groups in
                groups[0].map { Mention(field: name.field, range: $0) }
            }
        }
        .sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    var statesEnergy: Bool {
        mentions.contains { $0.field == .energyKcal }
    }

    /// Where a table or a list names its columns.
    var heading: String {
        let energy = mentions.first { $0.field == .energyKcal } ?? mentions.first
        return energy.map { String(text[..<$0.range.lowerBound]) } ?? text
    }

    var beforeFirstMention: String {
        mentions.first.map { String(text[..<$0.range.lowerBound]) } ?? text
    }

    /// Each nutrient with the text up to the next one. The last may state its numbers on the following line.
    func statements(continuedBy next: String) -> [(NutritionLabel.Field, String)] {
        // Ingredients can share a line with the start of a list.
        let first = mentions.firstIndex { $0.field == .energyKcal } ?? 0
        return mentions.indices.dropFirst(first).compactMap { index in
            guard let field = mentions[index].field else { return nil }
            let isLast = index == mentions.count - 1
            let end = isLast ? text.endIndex : mentions[index + 1].range.lowerBound
            let own = String(text[mentions[index].range.upperBound ..< end])
            return (field, isLast && !own.contains(where: \.isNumber) ? own + " " + next : own)
        }
    }
}
