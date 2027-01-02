/// What the amounts of a row are measured against, and what the named substance is a part of.
extension LabelLine {
    private static let number = #"(\d+(?:[.,]\d+)?)"#
    private static let per = #"(?:(?<!\p{L})(?:per|in|each|every|w|na|za|в|у|на|за)(?!\p{L})|/) ?"#

    /// Millilitres of a serving or a column: "Serving size: 0.5 ml", "Zawartość w 1 ml", "IU/ml". A larger
    /// volume is the bottle, or the water to drink with it.
    var volumes: [Double] {
        guard !describesPack else { return [] }
        let stated = Self.numbers(#"(?<![\d.,])\#(Self.number) ?(?:ml|мл)(?!\p{L})"#, in: text)
            .filter { $0 <= 15 }
        return contains(Self.per + #"(?:ml|мл)(?!\p{L})"#) ? stated + [1] : stated
    }

    /// Grams of powder a column is for: "per 10 g", "w 5 g".
    var gramsOfColumn: [Double] {
        Self.numbers(Self.per + Self.number + #" ?(?:g|г)(?!\p{L})"#, in: text)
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
    /// "Cod liver oil 500 mg, of which Vitamin A 375 µg".
    var namesOnlyAnAddition: Bool {
        guard let first = SupplementSubstance.mentions(in: text).first else { return false }
        let before = String(text[..<first.range.lowerBound])
        guard let link = LabelText.ranges(Self.link, in: before).last?[0] else { return false }
        let known = SupplementSubstance.brands.map(\.pattern) + [Self.omegaOil]
        let product = known.reduce(String(before[..<link.lowerBound])) { text, pattern in
            text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        // "with Vitamin C" continues a name on another row.
        return !contains(Self.omegaOil) && !LabelText.contains(#"[\p{L}\d]"#, in: product)
            || !LabelVocabulary.knowsAllWords(in: LabelAmount.removingAll(from: product))
    }

    private static let link = LabelVocabulary.including
        + #"|[+&]|(?<!\p{L})(?:with|and|plus|contains|provides|z|ze|i|oraz|zawiera"#
        + #"|з|із|зі|та|і|містить)(?!\p{L})"#

    // MARK: - Omega-3

    /// Omega-3 is a part of these, and packs often print the weight of the whole oil beside its name.
    private static let omegaOil = #"(?:fish|krill|algae|algal)(?: liver)? oil"#
        + #"|olej\p{L}* (?:z )?(?:ryb|kryl|alg)\p{L}*"#
        + #"|(?:риб\p{L}*|рибʼяч\p{L}*|риб['’]яч\p{L}*) жир\p{L}*|олі\p{L}* (?:з )?(?:криля|водорост)\p{L}*"#

    var namesOmegaOil: Bool {
        contains(Self.omegaOil)
    }

    /// The largest weight in a row about the oil is the oil.
    var oilMicrograms: Double? {
        namesOmegaOil ? LabelAmount.all(in: text).compactMap(\.micrograms).max() : nil
    }

    /// The weight of EPA or DHA.
    func micrograms(ofAcid pattern: String) -> Double? {
        guard let name = LabelText.ranges(#"(?<!\p{L})(?:\#(pattern))(?!\p{L})"#, in: text).first?[0] else {
            return nil
        }
        return LabelAmount.all(in: String(text[name.upperBound...])).first?.micrograms
    }
}
