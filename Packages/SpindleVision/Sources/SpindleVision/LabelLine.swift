import Foundation

/// A row prepared for matching. It can state a dose only when every word and number in it is accounted for.
struct LabelLine {
    let text: String
    let height: Double
    let mentions: [SupplementSubstance.Mention]
    /// The row without "(as magnesium citrate)", which names the source and not another ingredient.
    private let statement: String
    private let holdsWholeDose: Bool

    init(_ row: LabelScan.Row) {
        text = LabelText.folded(row.text)
        height = row.height
        statement = Self.statement(in: text)
        mentions = SupplementSubstance.mentions(in: statement)
        holdsWholeDose = Self.isUnderstood(statement, mentions: mentions)
    }

    /// "Magnesium citrate 1200 mg, including magnesium 200 mg" states the 200 mg.
    private static func statement(in text: String) -> String {
        var statement = text.replacingOccurrences(
            of: #"\([^()]*(?:"# + LabelVocabulary.sources + #")[^()]*(?:\)|$)"#,
            with: " ",
            options: .regularExpression
        )
        if let part = statement.range(of: LabelVocabulary.including, options: .regularExpression) {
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

    /// Net weight is not a dose.
    var describesPack: Bool {
        contains(#"(?<!\p{L})(net|netto|masa|нетто|маса)(?!\p{L})"#)
    }

    var describesPer100: Bool {
        contains(#"(?<!\d)100 ?(?:(?:g|г|ml|мл)(?!\p{L})|gram|грам|mil+ilit|мілілітр)"#)
    }

    var describesServing: Bool {
        contains("serving|porcj|порці|dawk|dose|доз|" + LabelVocabulary.units)
    }

    /// "Serving size: 2 capsules", "2 kapsułki dziennie", "20 drops". Larger counts of anything but drops are
    /// the pack.
    var describesSeveralUnits: Bool {
        let few = #"(?<![\p{L}\d.,])(?:[2-9]|1[0-2]|\#(LabelVocabulary.severalInWords))(?: ?\(\d+\))?"#
        return contains(few + #" (?:\p{L}+ )?(?:\#(LabelVocabulary.units))"#)
            || contains(#"(?<![\p{L}\d.,])(?:[2-9]|[1-9]\d) (?:drop|kropl|крапл)"#)
    }

    /// "100 mg per capsule", "w 1 tabletce", "500 mg each".
    var describesOneUnit: Bool {
        contains(LabelVocabulary.units + #"|(?<!\p{L})(?:each|kazd|кожн)"#) && !describesSeveralUnits
    }

    /// The weight of the serving itself, such as "serving size 0.6 g".
    var describesServingWeight: Bool {
        contains("weight|waga|вага|serving size|wielkosc porcji|розмір порції")
            || contains("(?:" + LabelVocabulary.units + #")\p{L}* ?\("#)
    }

    /// The weight of what is swallowed, filler and shell included: "2 capsules (1200 mg)".
    var describesCapsuleWeight: Bool {
        contains("(?:" + LabelVocabulary.swallowed + #")\p{L}* ?\([^)]*\d"#)
    }

    /// "Magnesium citrate", "cytrynian magnezu", "магній цитрат".
    var namesSalt: Bool {
        contains(LabelVocabulary.salts)
    }

    private func contains(_ pattern: String) -> Bool {
        LabelText.contains(pattern, in: text)
    }

    // MARK: - Amounts

    /// Every amount in a row that holds nothing else of unknown meaning.
    var amounts: [LabelAmount] {
        guard holdsWholeDose else { return [] }
        // "Omega 3 500 mg" is 500 mg.
        var rest = statement
        for mention in mentions.reversed() {
            rest.replaceSubrange(mention.range, with: " ; ")
        }
        return LabelAmount.all(in: rest)
    }

    /// Amounts of one substance. With several in the row, each needs its own amount right after it, because
    /// "D3 K2 2000 IU 100 µg" does not say which is whose.
    func amounts(of substance: SupplementSubstance) -> [LabelAmount] {
        guard
            holdsWholeDose, !describesCapsuleWeight, let first = mentions.first,
            mentions.contains(where: { $0.substance == substance }),
            // "Magnesium citrate 1200 mg" weighs the salt.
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
