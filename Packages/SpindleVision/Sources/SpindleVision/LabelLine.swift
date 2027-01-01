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
        contains("serving|porcj|порці|dawk|dose|доз|" + LabelVocabulary.units)
    }

    /// "Serving size: 2 capsules", "2 kapsułki dziennie".
    var describesSeveralUnits: Bool {
        contains(#"(?<![\p{L}\d.,])(?:[2-9]|1\d|\#(Self.severalInWords)) (?:\p{L}+ )?(?:"# + LabelVocabulary
            .units + ")")
            && contains("serving|porcj|порці|dawk|dose|доз|dzien|daily|день|добу|take|stosow|приим")
    }

    /// "100 mg per capsule", "w 1 tabletce".
    var describesOneUnit: Bool {
        contains(LabelVocabulary.units) && !describesSeveralUnits
    }

    private static let severalInWords = "two|three|four|dwie|dwa|trzy|cztery|дві|два|три|чотири"

    /// Whether nothing in the row could give its amount another meaning, such as "shell" or "total weight".
    var isUnderstood: Bool {
        var rest = text
        for mention in mentions.reversed() {
            rest.replaceSubrange(mention.range, with: " ")
        }
        for brand in SupplementSubstance.brands {
            rest = rest.replacingOccurrences(of: brand.pattern, with: " ", options: .regularExpression)
        }
        return LabelVocabulary.knowsAllWords(in: LabelAmount.removingAll(from: rest))
    }

    /// The weight of the capsules themselves, such as "2 capsules (1200 mg)" or "serving size 0.6 g".
    var describesUnitWeight: Bool {
        contains("weight|waga|вага|serving size|wielkosc porcji|розмір порції")
            || contains("(?:" + LabelVocabulary.units + #")\p{L}* ?\("#)
    }

    /// "Magnesium citrate", "cytrynian magnezu", "магній цитрат".
    var namesSalt: Bool {
        contains(LabelVocabulary.salts)
    }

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
            let following = String(text[mentions[index].range.upperBound ..< end])
            // "Zinc (from 140 mg zinc gluconate)" weighs the salt that follows.
            if substance.isMineral, LabelAmount.isLast(in: following), index + 1 < mentions.count {
                let next = index + 2 < mentions.count ? mentions[index + 2].range.lowerBound : text.endIndex
                if weighsSalt(String(text[end ..< next])) {
                    return []
                }
            }
            let after = LabelAmount.all(in: following)
            guard mentions.count == 1 else { return after }
            return LabelAmount.all(in: String(text[..<mentions[index].range.lowerBound])) + after
        }
    }

    /// "Magnesium citrate 1200 mg" weighs the salt. "Magnesium (as citrate) 200 mg" states the mineral.
    private func weighsSalt(_ part: String) -> Bool {
        let source = #"(?<!\p{L})(as|from|jako|z|ze|postaci|formie|з|із|вигляді|формі) (?:\p{L}+ )?"#
        return LabelText.contains(LabelVocabulary.salts, in: part)
            && !LabelText.contains(source + LabelVocabulary.salts, in: part)
    }
}
