/// What the amounts of a row are measured against, and what the named substance is a part of.
extension LabelLine {
    private static let number = #"(\d+(?:[.,]\d+)?)"#
    private static let per = #"(?:(?<!\p{L})(?:per|in|each|every|w|na|za|в|у|на|за)(?!\p{L})|/) ?"#
    private static let millilitre = #"(?:ml|мл|mil+ilit\p{L}*|мілілітр\p{L}*)(?!\p{L})"#
    private static let drink = #"(?! (?:\p{L}+ ){0,2}"#
        + #"(?:water|wod|вод|juice|sok|сок|milk|mlek|молок|liquid|plyn|рідин))"#

    /// Millilitres of a serving or a column: "Serving size: 0.5 ml", "Zawartość w 1 ml", "IU/ml". A large
    /// volume with no such words is the bottle.
    var volumes: [Double] {
        guard !describesPack, !describesPer100 else { return [] }
        let volume = #"(?<![\d.,])\#(Self.number) ?\#(Self.millilitre)\#(Self.drink)"#
        let isMeasure = describesIntake || statesContent || contains(Self.per + volume)
        let stated = Self.numbers(volume, in: text).filter { isMeasure || $0 <= 15 }
        return contains(Self.per + Self.millilitre) ? stated + [1] : stated
    }

    /// Grams of powder a column is for: "per 10 g", "w 5 g".
    var gramsOfColumn: [Double] {
        Self.numbers(Self.per + Self.number + #" ?(?:g|г)(?!\p{L})"#, in: text)
    }

    var statesAnyAmount: Bool {
        !LabelAmount.all(in: text).isEmpty
    }

    var weightsInGrams: [Double] {
        LabelAmount.all(in: text).compactMap { $0.unit == .grams ? $0.value : nil }
    }

    private static func numbers(_ pattern: String, in text: String) -> [Double] {
        LabelText.matches(pattern, in: text).compactMap {
            Double($0[1].replacingOccurrences(of: ",", with: "."))
        }
    }

    /// Whether the first substance only comes with something this app does not know: "Ginseng with Vitamin
    /// C",
    /// "Cod liver oil 500 mg, of which Vitamin A 375 µg". A plain word before it is taken for a brand.
    var namesOnlyAnAddition: Bool {
        guard let first = SupplementSubstance.mentions(in: text).first else { return false }
        if first.substance.name == "Omega-3", namesOil {
            return false
        }
        let before = Self.withoutBrandsAndAmounts(String(text[..<first.range.lowerBound]))
        guard let unknown = LabelVocabulary.unknownWords(in: before).first else {
            // "with Vitamin C" continues a name on another row.
            return LabelText.contains("^ *(?:" + Self.link + ")", in: before)
        }
        return LabelText.contains(Self.link, in: String(before[unknown.upperBound...]))
    }

    /// Words this app does not know before the first substance, or in a row without one.
    var unknownWords: Set<String> {
        let end = mentions.isEmpty ? text.endIndex : SupplementSubstance.mentions(in: text).first?.range
            .lowerBound
        let before = Self.withoutBrandsAndAmounts(String(text[..<(end ?? text.endIndex)]))
        return Set(LabelVocabulary.unknownWords(in: before).map { String(before[$0]) }
            .filter { $0.count > 3 })
    }

    private static func withoutBrandsAndAmounts(_ text: String) -> String {
        LabelAmount
            .removingAll(from: SupplementSubstance.brands.map(\.pattern).reduce(text) { text, pattern in
                text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
            })
    }

    /// Any sign but those inside a name, such as "Nature's", "Dr. Max" and "Prozis®", also links two things.
    private static let link = LabelVocabulary.including
        + #"|[^\p{L}\p{N}\s.'’®™-]|(?<!\p{L})-|-(?!\p{L})"#
        + #"|(?<!\p{L})(?:with|and|plus|contains|provides|z|ze|i|o|oraz"#
        + #"|zawiera|з|із|зі|та|і|містить)(?!\p{L})"#

    // MARK: - Omega-3

    /// Omega-3 is a part of an oil, and packs often print the weight of the whole oil beside its name.
    var namesOil: Bool {
        contains(#"(?<!\p{L})(?:oils?|olej\p{L}*|tran(?:u|em)?|олі[яіює]\p{L}*|жир(?:у|ом)?)(?!\p{L})"#)
    }

    /// The largest weight in a row about the oil is the oil.
    var oilMicrograms: Double? {
        namesOil ? LabelAmount.all(in: text).compactMap(\.micrograms).max() : nil
    }

    /// The weight of EPA or DHA.
    func micrograms(ofAcid pattern: String) -> Double? {
        guard let name = LabelText.ranges(#"(?<!\p{L})(?:\#(pattern))(?!\p{L})"#, in: text).first?[0] else {
            return nil
        }
        return LabelAmount.all(in: String(text[name.upperBound...])).first?.micrograms
    }
}
