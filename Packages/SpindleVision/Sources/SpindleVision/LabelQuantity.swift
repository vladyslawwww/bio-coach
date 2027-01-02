import Foundation

/// How much of the product a row talks about: "2 capsules", "0.5 ml", "one teaspoon", "per 10 grams".
struct LabelQuantity: Hashable {
    let count: Double
    /// The same for every word form and language of one unit. An unknown unit is known by its first letters.
    let unit: String

    private static let units: [(unit: String, pattern: String)] = [
        ("tablet", #"tab(?:let|[ls]?(?!\p{L}))|таб(?:лет|л?(?!\p{L}))"#),
        ("capsule", "kaps|caps|капс|softgel"),
        ("pill", "pill|pigul|пігул"),
        ("lozenge", "lozenge|pastyl|пастил"),
        ("gummy", "gumm|zelk|zelek|zuj|chew|жуи|желе"),
        ("piece", "szt|шт|piece"),
        ("drop", "drop|krop(?:l|el)|kr\\.|крап(?:л|ел)|кр\\."),
        ("scoop", "scoop|miark|мірн"),
        ("sachet", "sachet|saszet|саше|stick|стік"),
        ("ampoule", "ampul|ампул"),
        ("spray", "spray|спре"),
        ("teaspoon", #"teaspoon|tsp|lyzecz|чаин|ч\. ?л"#),
        ("tablespoon", #"tablespoon|tbsp|lyzk|lyzek|столов|ст\. ?л|ложк|ложок"#),
        ("ml", #"(?:ml|мл)(?!\p{L})|mil+ilit|мілілітр"#),
        ("oz", #"(?:fl\.? ?)?oz(?!\p{L})|(?:fluid )?ounce|uncj|унці"#),
        ("l", #"(?:l|л)(?![\p{L}-])|lit(?:er|re|r)|літр"#),
        ("g", #"(?:g|gr|г|гр)(?!\p{L})|gram|грам"#),
    ]

    private static let count = #"\d+(?:[.,]\d+)?"#
    private static let word: String = #"one|jedn\p{L}+|одн\p{L}+|"# + LabelVocabulary.severalInWords
    private static let end = #"(?!\p{L})(?: ?\([\p{L}\d]+\))?"#
    private static let start = #"(?<![\p{L}\d.,])"#
    private static let unitPattern = units.map(\.pattern).joined(separator: "|")
    /// Up to two words may stand between, as in "2 rapid release capsules".
    private static let known = #"\#(start)(?:(\#(count))|(\#(word)|an?))\#(end)"#
        + #" ?(?:\p{L}+ ){0,2}?(\#(unitPattern))"#
    private static let unknown = #"\#(start)(?:(\#(count))|(\#(word)))\#(end) ?(\p{L}{3,})"#

    private static let per = #"(?:(?<!\p{L})(?:per|in|for|each|every|w|we|na|za|dla|в|у|на|за|для|"#
        + #"kazd\p{L}+|кожн\p{L}+)"#
        + #"(?!\p{L})|/) ?"#
    private static let serving = #"(?:serving|porcj|порці|dawk|dose|доз)\p{L}*"#
    private static let content = #"(?<!\p{L})(?:contains?|provides?|zawiera\p{L}*|містить|містять)(?!\p{L})"#
    /// The drink to take it with.
    private static let drink = #"(?<!\p{L})(?:with|in|z|ze|w|з|із|в|у) (?:\p{L}+ )?\d+(?:[.,]\d+)? ?"#
        + #"(?:m?l|м?л|(?:fl\.? ?)?oz|lit(?:er|re|r)\p{L}*|літр\p{L}*"#
        + #"|mil+ilit\p{L}*|мілілітр\p{L}*) (?:\p{L}+ ){0,2}"#
        + #"(?:water|wod|вод|juice|sok|сок|milk|mlek|молок|liquid|plyn|рідин)\p{L}*"#
    /// Numbers of something else than the product.
    private static let others = #"serving|porcj|порці|dawk|dose|доз|times|raz|раз|single|glass|cup"#
        + "|szklan|склян"
        + "|pack|opak|упак|bottle|butel|пляш|флак|night|noc|ніч|meal|posil|water|wod|вод"
        + "|min|hour|godz|week|tyg|month|mies|year|lat|хвил|годин|тиж|міс|рок|day|dni|dzien|днів|день|mcg|мкг"

    /// Whether the amounts of the row are stated for a quantity: "per 1 ml", "Values for 2 capsules", "1
    /// żelek
    /// zawiera", "Amount per serving (1 ml)".
    static func statesBasis(in text: String) -> Bool {
        LabelText.contains(
            per + "(?:" + [serving, unitPattern, known, unknown].joined(separator: "|") + ")",
            in: text
        )
            || LabelText.contains(content, in: text)
    }

    /// The quantities an amount is stated for after "per", "in" or "/".
    private static func afterPer(in text: String) -> [Self] {
        let lead = per + "(?:" + serving + #" ?\(? ?)?"#
        let single = LabelText.matches(per + "(" + unitPattern + ")", in: text).compactMap { groups in
            unit(groups.last ?? "").map { Self(count: 1, unit: $0) }
        }
        return single + quantities(lead + "(?:" + known + ")", in: text)
            + quantities(lead + "(?:" + unknown + ")", in: text)
    }

    /// Every quantity of the product in a folded row without its doses. Only packs and nutrients are left
    /// out.
    static func all(in text: String, isIntake: Bool) -> [Self] {
        let text = withBothEnds(withDecimals(text)).replacingOccurrences(
            of: drink,
            with: " ",
            options: .regularExpression
        )
        let states = statesBasis(in: text)
        // "1 scoop provides 25 g" is not a 25 g scoop.
        let contents = LabelText.ranges(content, in: text).first?[0]?.lowerBound ?? text.endIndex
        let said = String(text[..<contents])
        let found = quantities(known, in: said)
        let hasPieces = found.contains { !["g", "ml", "l", "oz"].contains($0.unit) }
        let isWeighed = hasPieces || contents < text.endIndex || isIntake && !states
        let others = found.filter { quantity in
            switch quantity.unit {
            // "Active ingredients 10 g" heads a column, "Sugars 2 g" does not.
            case "g": isWeighed || quantity.count <= 60 && !namesNutrient(text)
            case "ml": isIntake || states || quantity.count < 100
            default: isIntake || states || quantity.count <= mostPieces(of: quantity.unit)
            }
        }
        let unfamiliar = isIntake || states ? quantities(unknown, in: said) : []
        return (afterPer(in: text) + headed(in: text) + others + unfamiliar)
            .filter { $0.count != 100 || !["g", "ml"].contains($0.unit) }
    }

    /// More than this is a pack, unless the row says to take them.
    private static func mostPieces(of unit: String) -> Double {
        ["sachet", "ampoule"].contains(unit) ? 3 : 12
    }

    /// "Nutrition facts (10 g)" and "Zawartość w porcji dziennej: 10 g", but not "Sugars: 2 g".
    private static func headed(in text: String) -> [Self] {
        namesNutrient(text) ? [] : quantities("[(:] ?(?:" + known + ")", in: text)
    }

    /// Whether the row is about a part of the product: "Sugars 2 g", "L-Leucine: 4 g", or one this app knows.
    private static func namesNutrient(_ text: String) -> Bool {
        LabelText.contains(
            #";|(?<!\p{L})(?:protein|bialk|fat|tluszcz|carb|weglow|sugar|satur|nasyc|fib|blonnik|cuk|salt"#
                + #"|sol|sod|білк|жир|вугл|цук|сіль|солі|кліт|насич|натрі|(?:iso)?leu[ck]|izoleu|valin|walin"#
                + #"|ізолеи|леицин|валін|[dl]-)"#,
            in: text
        )
    }

    /// Whether the row holds quantities and no other words, as a column heading or a pack does.
    static func isBare(_ text: String) -> Bool {
        let rest = [
            known + #"\p{L}*"#,
            LabelVocabulary.dailyShare,
            per,
            #"(?<!\p{L})(?:rws|dv|nrv|днс)(?!\p{L})"#,
        ]
        .reduce(withDecimals(text)) { text, pattern in
            text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        return LabelText.contains(known, in: withDecimals(text)) && !rest.contains(where: \.isLetter)
    }

    /// "1-2 tablets" is one tablet and two tablets.
    private static func withBothEnds(_ text: String) -> String {
        let counts = #"(?<![\p{L}\d.,-])(\#(count)) ?[-−~\x{2013}\x{2014}] ?(\#(count))"#
        return text.replacingOccurrences(
            of: counts + #" ?((?:\p{L}+ ){0,2}?(?:\#(unitPattern)))"#,
            with: "$1 $3, $2 $3",
            options: .regularExpression
        )
    }

    /// "½", "1 1/2", "half a" and "pół" as decimal numbers.
    private static func withDecimals(_ text: String) -> String {
        let plain = fractions.reduce(text) { text, fraction in
            text.replacingOccurrences(of: fraction.words, with: fraction.digits, options: .regularExpression)
        }
        return LabelText.ranges(
            #"(?<![\d.,/])(?:(\d+) (?:and |i |і )?)?([1-9]) ?/ ?([2-9])(?![\d/])"#,
            in: plain
        )
        .reversed().reduce(into: plain) { result, groups in
            let numbers = groups.map { $0.flatMap { Double(plain[$0]) } }
            guard let range = groups[0], let top = numbers[2], let bottom = numbers[3] else { return }
            result.replaceSubrange(range, with: "\((numbers[1] ?? 0) + top / bottom)")
        }
    }

    private static let fractions: [(words: String, digits: String)] = [
        ("⁄", "/"), (" ?½", " 1/2"), (" ?¼", " 1/4"), (" ?¾", " 3/4"), (" ?⅓", " 1/3"), (" ?⅔", " 2/3"),
        (#"(?<!\p{L})(?:poltor\p{L}*|півтор\p{L}*)"#, "1.5"),
        (#"(?<!\p{L})(?:(?:one|an?)[ -])?half(?: of)?(?: an?)?(?!\p{L})"#, "1/2"),
        (#"(?<!\p{L})(?:pol|polow\p{L}*|пів|половин\p{L}*)(?!\p{L})"#, "1/2"),
        (#"(?<!\p{L})(?:pol|пів)(?=(?:\#(unitPattern)))"#, "1/2 "),
        (#"(?<!\p{L})three quarters(?: of)?(?: an?)?(?!\p{L})"#, "3/4"),
        (#"(?<!\p{L})(?:(?:one|a) )?quarter(?: of)?(?: an?)?(?!\p{L})"#, "1/4"),
        (#"(?<!\p{L})(?:cwierc|чверт\p{L}*)(?!\p{L})"#, "1/4"),
    ]

    private static func quantities(_ pattern: String, in text: String) -> [Self] {
        LabelText.matches(pattern, in: text).compactMap { groups in
            guard let unit = unit(groups[3]) else { return nil }
            if let count = Double(groups[1].replacingOccurrences(of: ",", with: ".")) {
                return Self(count: count, unit: unit)
            }
            let several = LabelVocabulary.countsInWords.first {
                LabelText.contains("^(?:" + $0.words + ")$", in: groups[2])
            }
            return Self(count: several?.count ?? 1, unit: unit)
        }
    }

    private static func unit(_ word: String) -> String? {
        if let known = units.first(where: { LabelText.contains("^(?:" + $0.pattern + ")", in: word) }) {
            return known.unit
        }
        return LabelText.contains("^(?:" + others + ")", in: word) ? nil : String(word.prefix(4))
    }
}
