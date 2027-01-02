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
        ("drop", "drop|krop(?:l|el)|крап(?:л|ел)"),
        ("scoop", "scoop|miark|мірн"),
        ("sachet", "sachet|saszet|саше|stick|стік"),
        ("ampoule", "ampul|ампул"),
        ("spray", "spray|спре"),
        ("teaspoon", "teaspoon|tsp|lyzecz|чаин"),
        ("tablespoon", "tablespoon|tbsp|lyzk|lyzek|столов"),
        ("ml", #"(?:ml|мл)(?!\p{L})|mil+ilit|мілілітр"#),
        ("g", #"(?:g|gr|г|гр)(?!\p{L})|gram|грам"#),
    ]

    private static let number: String = #"(?:(\d+(?:[.,]\d+)?)|(one|an?|jedn\p{L}+|одн\p{L}+|"#
        + LabelVocabulary.severalInWords + #"))(?!\p{L})(?: ?\([\p{L}\d]+\))?"#
    /// Up to two words may stand between, as in "2 rapid release capsules".
    private static let known = #"(?<![\p{L}\d.,])\#(number) ?(?:\p{L}+ ){0,2}?(\#(unitPattern))"#
    private static let unknown = #"(?<![\p{L}\d.,])\#(number) ?(\p{L}{3,})"#
    private static let unitPattern = units.map(\.pattern).joined(separator: "|")

    private static let per = #"(?:(?<!\p{L})(?:per|in|each|every|w|we|na|za|в|у|на|за|kazd\p{L}+|кожн\p{L}+)"#
        + #"(?!\p{L})|/) ?"#
    private static let content = #"(?<!\p{L})(?:contains?|provides?|zawiera\p{L}*|містить|містять)(?!\p{L})"#
    /// The drink to take it with.
    private static let drink = #"(?<!\p{L})(?:with|in|z|ze|w|з|із|в|у) (?:\p{L}+ )?\d+(?:[.,]\d+)? ?"#
        + #"(?:ml|мл|mil+ilit\p{L}*|мілілітр\p{L}*) (?:\p{L}+ ){0,2}"#
        + #"(?:water|wod|вод|juice|sok|сок|milk|mlek|молок|liquid|plyn|рідин)\p{L}*"#
    /// Numbers of something else than the product.
    private static let others = #"serving|porcj|порці|dawk|dose|доз|times|raz|раз"#
        + "|min|hour|godz|week|tyg|month|mies|year|lat|хвил|годин|тиж|міс|рок|day|dni|днів"

    /// Every quantity in a folded row.
    static func all(in text: String) -> [Self] {
        quantities(known, in: withoutDrink(text)) + quantities(unknown, in: withoutDrink(text))
    }

    /// The quantities an amount is stated for: "per 1 ml", "w 2 kapsułkach", "IU/drop", "1 żelek zawiera", or
    /// a heading with nothing but one piece or a small volume.
    static func bases(in text: String) -> [Self] {
        let text = withoutDrink(text)
        let named = quantities(per + "(?:" + known + ")", in: text)
            + quantities(per + "(?:" + unknown + ")", in: text)
        let single = LabelText.matches(per + "(" + unitPattern + ")", in: text).compactMap { groups in
            unit(groups.last ?? "").map { Self(count: 1, unit: $0) }
        }
        let all = quantities(known, in: text)
        if LabelText.contains(content, in: text) {
            return named + single + all + quantities(unknown, in: text)
        }
        let isHeading = LabelText.contains(
            #"^[^\p{L}]*\#(known)\p{L}*[^\p{L}]*(?:(?:rws|dv|nrv|днс)\W*)?$"#,
            in: text
        )
        let heading = isHeading ? all.filter { $0.unit == "ml" ? $0.count <= 15 : $0.count == 1 } : []
        return named + single + heading.filter { $0.unit != "g" }
    }

    private static func withoutDrink(_ text: String) -> String {
        text.replacingOccurrences(of: drink, with: " ", options: .regularExpression)
    }

    private static func quantities(_ pattern: String, in text: String) -> [Self] {
        LabelText.matches(pattern, in: text).compactMap { groups in
            guard groups.count > 3, let unit = unit(groups[3]) else { return nil }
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
        let isOther = LabelText.contains("^(?:" + others + "|mcg|мкг)", in: word)
        return isOther ? nil : String(word.prefix(4))
    }
}
