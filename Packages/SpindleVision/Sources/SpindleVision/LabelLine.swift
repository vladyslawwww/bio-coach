import Foundation

/// A row prepared for matching. It can state a dose only when every word and number in it is accounted for.
struct LabelLine {
    let text: String
    let height: Double
    private let span: ClosedRange<Double>?

    func sharesPanel(with other: Self) -> Bool {
        guard let span, let otherSpan = other.span else { return true }
        return span.overlaps(otherSpan)
    }

    let mentions: [SupplementSubstance.Mention]
    /// The row without "(as magnesium citrate)", which names the source and not another ingredient.
    let statement: String
    let holdsWholeDose: Bool

    init(_ row: LabelScan.Row) {
        text = LabelText.folded(row.text)
        height = row.height
        span = row.span
        statement = Self.statement(in: text)
        mentions = SupplementSubstance.mentions(in: statement)
        holdsWholeDose = Self.isUnderstood(statement, mentions: mentions)
    }

    /// "Magnesium citrate 1200 mg, including magnesium 200 mg" states the 200 mg.
    private static func statement(in text: String) -> String {
        var statement = [LabelVocabulary.fillers, LabelVocabulary.forms].reduce(text) { text, pattern in
            text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        // Keep brackets that carry elemental doses, salt-weight qualifiers, or serving counts.
        let keep = "(?:" + LabelVocabulary.including + "|" + LabelVocabulary.units
            + "|elemental|weight|waga|вага|total|calkowit|загальн)"
        for groups in LabelText.ranges(
            #"\([^()]*(?:"# + LabelVocabulary.sources + #")[^()]*(?:\)|$)"#,
            in: statement
        ).reversed() {
            guard let range = groups[0], !LabelText.contains(keep, in: String(statement[range])) else {
                continue
            }
            statement.replaceSubrange(range, with: " ")
        }
        if
            let part = statement.range(of: LabelVocabulary.including, options: .regularExpression),
            LabelText.contains(LabelVocabulary.salts, in: String(statement[..<part.lowerBound]))
            || SupplementSubstance.mentions(in: String(statement[..<part.lowerBound])).isEmpty
        {
            statement = String(statement[part.upperBound...])
        }
        return statement
    }

    /// Whether nothing in the row could give its amount another meaning, such as "shell", "total weight", or
    /// the 1 of "1, 4 mg".
    private static func isUnderstood(_ text: String, mentions: [SupplementSubstance.Mention]) -> Bool {
        // "Vitamin D 3 500 IU" is 500 of D3 or 3500 of D.
        guard !LabelText.contains(#"(?<!\p{L})[dkдк] [123] [1-9]\d\d(?!\d)"#, in: text) else { return false }
        var rest = text
        for mention in mentions.reversed() {
            rest.replaceSubrange(mention.range, with: " ")
        }
        for pattern in SupplementSubstance.brands.map(\.pattern) + [LabelVocabulary.dailyShare] {
            rest = rest.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        rest = LabelAmount.removingAll(from: rest)
        rest = rest.replacingOccurrences(
            of: #"(?<![\p{L}\d.,])\d{1,3} (?=(?:"# + LabelVocabulary.units + "))",
            with: " ",
            options: .regularExpression
        )
        return LabelVocabulary.knowsAllWords(in: rest) && !LabelText.contains("[\\d×~≈<>≤≥=±]", in: rest)
    }

    // MARK: - What the row is about

    /// Words that are no substance, brand or label wording this app knows, such as the name of a herb.
    var namesUnknownThing: Bool {
        guard mentions.isEmpty, contains(#"\p{L}{3}"#) else { return false }
        let rest = SupplementSubstance.brands.map(\.pattern).reduce(text) { text, brand in
            text.replacingOccurrences(of: brand, with: " ", options: .regularExpression)
        }
        return !LabelVocabulary.knowsAllWords(in: LabelAmount.removingAll(from: rest))
    }

    /// Net weight is not a dose.
    var describesPack: Bool {
        contains(#"(?<!\p{L})(net|netto|masa|нетто|маса)(?!\p{L})"#)
    }

    /// "Magnesium citrate", "cytrynian magnezu", "магній цитрат".
    var namesSalt: Bool {
        contains(LabelVocabulary.salts)
    }

    func contains(_ pattern: String) -> Bool {
        LabelText.contains(pattern, in: text)
    }

    // MARK: - Amounts

    /// Every amount in a row that holds nothing else of unknown meaning.
    var amounts: [LabelAmount] {
        guard holdsWholeDose else { return [] }
        return LabelAmount.all(in: withoutNames)
    }

    /// The row with a mark in place of each substance, because "Omega 3 500 mg" is 500 mg.
    var withoutNames: String {
        var rest = statement
        for mention in mentions.reversed() {
            rest.replaceSubrange(mention.range, with: " ; ")
        }
        return rest
    }

    /// Amounts of one substance. With several in the row, each needs its own amount right after it, because
    /// "D3 K2 2000 IU 100 µg" does not say which is whose.
    func amounts(of substance: SupplementSubstance) -> [LabelAmount] {
        guard
            holdsWholeDose, !describesCapsuleWeight, let first = mentions.first,
            mentions.contains(where: { $0.substance == substance }),
            // "Magnesium citrate 1200 mg" weighs the salt.
            substance.isDosedByWeight || !weighsContainer,
            !(substance.isMineral && LabelText.contains(LabelVocabulary.salts, in: statement))
        else { return [] }
        if mentions.count == 1 {
            return amounts
        }
        let ends = mentions.dropFirst().map(\.range.lowerBound) + [statement.endIndex]
        let own = zip(mentions, ends).map { mention, end in
            LabelAmount.all(in: String(statement[mention.range.upperBound ..< end]))
        }
        guard
            LabelAmount.all(in: String(statement[..<first.range.lowerBound])).isEmpty,
            !own.contains(where: \.isEmpty)
        else { return [] }
        return zip(mentions, own).filter { $0.0.substance == substance }.flatMap(\.1)
    }
}
