import Foundation

/// A row prepared for matching.
struct LabelLine {
    let text: String
    let height: Double
    let mentions: [SupplementSubstance.Mention]

    init(_ row: LabelScan.Row) {
        text = LabelText.folded(row.text)
        height = row.height
        mentions = SupplementSubstance.mentions(in: text)
    }

    /// Net weight is not a dose.
    var describesPack: Bool {
        contains(#"(?<!\p{L})(net|netto|masa|нетто|маса)(?!\p{L})"#)
    }

    var describesPer100: Bool {
        contains(#"(?<!\d)100 ?(g|г|ml|мл)(?!\p{L})"#)
    }

    var describesServing: Bool {
        contains(#"serving|porcj|порці|dawk|dose|доз|scoop|miark|мірн|"# + Self.units)
    }

    /// "Serving size: 2 capsules", "2 kapsułki dziennie".
    var describesSeveralUnits: Bool {
        contains(#"(?<![\d.,])([2-9]|1\d) (?:\p{L}+ )?("# + Self.units + ")")
            && contains("serving|porcj|порці|dawk|dose|доз|dzien|daily|день|добу|take|stosow|прийм")
    }

    /// "100 mg per capsule", "w 1 tabletce".
    var describesOneUnit: Bool {
        contains(Self.units) && !describesSeveralUnits
    }

    /// The weight of the capsules themselves, such as "2 capsules (1200 mg)" or "serving size 0.6 g".
    var describesUnitWeight: Bool {
        contains("weight|waga|вага|serving size|wielkosc porcji|розмір порції")
            || contains("(?:" + Self.units + #")\p{L}* ?\("#)
    }

    /// "Magnesium citrate", "cytrynian magnezu", "магній цитрат".
    var namesSalt: Bool {
        contains(Self.salt)
    }

    private static let units = "tablet|таблет|kaps|caps|капсул|softgel"
    private static let salt = #"(?<!\p{L})\p{L}*(?:"# + [
        "citrat|cytrynian|цитрат|oxide|tlen|оксид|glycinat|glicynian|гліцинат|chlor|хлорид",
        "malat|jablczan|малат|taurat|taurynian|таурат|sul[fp]h?at|siarczan|сульфат",
        "carbonat|weglan|карбонат|gluconat|glukonian|глюконат|picolinat|pikolinian|піколінат",
        "threonat|treonian|треонат|lactat|mleczan|лактат|fumarat|fumaran|фумарат|iodide|jodek|йодид",
    ].joined(separator: "|") + ")"

    private func contains(_ pattern: String) -> Bool {
        LabelText.contains(pattern, in: text)
    }

    /// Amounts printed after the substance, and before it when the row names nothing else.
    func amounts(of substance: SupplementSubstance) -> [LabelAmount] {
        mentions.indices.filter { mentions[$0].substance == substance }.flatMap { index -> [LabelAmount] in
            let start = index == 0 ? text.startIndex : mentions[index - 1].range.upperBound
            let end = index + 1 < mentions.count ? mentions[index + 1].range.lowerBound : text.endIndex
            if substance.isMineral, weighsSalt(String(text[start ..< end])) {
                return []
            }
            let after = LabelAmount.all(in: String(text[mentions[index].range.upperBound ..< end]))
            guard mentions.count == 1 else { return after }
            return LabelAmount.all(in: String(text[..<mentions[index].range.lowerBound])) + after
        }
    }

    /// "Magnesium citrate 1200 mg" weighs the salt. "Magnesium (as citrate) 200 mg" states the mineral.
    private func weighsSalt(_ part: String) -> Bool {
        let source = #"(?<!\p{L})(as|from|jako|z|ze|postaci|formie|з|із|вигляді|формі) (?:\p{L}+ )?"#
        return LabelText.contains(Self.salt, in: part) && !LabelText.contains(source + Self.salt, in: part)
    }
}
