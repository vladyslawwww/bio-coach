/// What the amounts of a row are measured against, and what the named substance is a part of.
extension LabelLine {
    /// How much of the product the row talks about, without the pack.
    var quantities: Set<LabelQuantity> {
        describesPack ? [] : Set(LabelQuantity.all(in: withoutDoses, isIntake: describesIntake))
    }

    /// Whether the quantities are taken at once, and not what an amount is stated for.
    var statesServing: Bool {
        describesIntake && !LabelQuantity.statesBasis(in: withoutDoses)
    }

    /// Whether the row is one quantity alone, such as the value of "Serving size" read as its own row.
    var isOnlyAQuantity: Bool {
        LabelQuantity.isBare(withoutDoses)
    }

    /// "Omega 3 capsules" are not three capsules, "5 mg tablets" are not five, and "Creatine 3 g" is a dose.
    private var withoutDoses: String {
        let named = SupplementSubstance.mentions(in: text).reversed().reduce(into: text) { text, mention in
            text.replaceSubrange(mention.range, with: ";")
        }
        let isPer = #"(?:per|for|na|dla|w|в|у|на|для)"#
        let doses = #";(?: (?!\#(isPer) )\p{L}+){0,3} ?\(?\d+(?:[.,]\d+)? ?(?:g|г)(?!\p{L})"#
            + #"|\d+(?:[.,]\d+)? ?(?:g|г) ;"#
        return LabelAmount.removingSmall(
            from: named.replacingOccurrences(of: doses, with: ";", options: .regularExpression)
        )
    }

    // MARK: - The product

    /// Whether the row names the first substance and not something it is added to or a part of: "Ginseng with
    /// Vitamin C", "Cod liver oil 500 mg Vitamin A 375 µg". An unknown word can be a brand or a herb, and
    /// only
    /// the user can tell.
    var namesItsSubstance: Bool {
        guard let first = SupplementSubstance.mentions(in: text).first else { return false }
        if first.substance.name == "Omega-3", namesOil {
            return true
        }
        let before = Self.withoutBrandsAndAmounts(String(text[..<first.range.lowerBound]))
        return LabelVocabulary.unknownWords(in: LabelVocabulary.withoutKinds(before)).isEmpty
            && !LabelText.contains(#"^ *(?:[+&/,]|(?:"# + LabelVocabulary.links + #")(?!\p{L}))"#, in: before)
    }

    /// Words this app does not know in a row without a substance.
    var unknownWords: [String] {
        let rest = Self.withoutBrandsAndAmounts(text)
        return mentions.isEmpty ? LabelVocabulary.unknownWords(in: rest).map { String(rest[$0]) } : []
    }

    /// "Ostropest" is the product of "Ekstrakt z ostropestu 200 mg". A brand has no amount of its own.
    func states(amountOf words: [String]) -> Bool {
        guard !LabelAmount.all(in: text).isEmpty else { return false }
        let rest = Self.withoutBrandsAndAmounts(text)
        return LabelVocabulary.unknownWords(in: rest).map { String(rest[$0]) }.contains { own in
            words.contains { $0 == own || $0.commonPrefix(with: own).count >= 4 }
        }
    }

    private static func withoutBrandsAndAmounts(_ text: String) -> String {
        let brands = SupplementSubstance.brands.map(\.pattern).joined(separator: "|")
        return LabelAmount.removingAll(
            from: text.replacingOccurrences(of: brands, with: " ", options: .regularExpression)
        )
    }

    // MARK: - Omega-3

    /// Omega-3 is a part of an oil, and packs often print the weight of the whole oil beside its name.
    var namesOil: Bool {
        contains(#"(?<!\p{L})(?:oils?|olej\p{L}*|tran(?:u|em)?|tluszcz(?:u|em)?"#
            + #"|олі[яіює]\p{L}*|жир(?:у|ом)?)(?!\p{L})"#)
    }

    /// The largest weight in a row about the oil is the oil.
    var oilMicrograms: Double? {
        namesOil ? LabelAmount.all(in: text).compactMap(\.micrograms).max() : nil
    }

    /// The weights of EPA and DHA in the row, whichever side of the name they stand on. Two weights for one
    /// name are two columns, whose sum means nothing, so they count as more than any oil holds.
    var acidMicrograms: [Double] {
        let names = LabelText.matches(#"(?<!\p{L})(?:epa|dha|епк|епа|дгк|дга)(?!\p{L})"#, in: text).count
        guard mentions.isEmpty, names > 0 else { return [] }
        let weights = LabelAmount.all(in: text).compactMap(\.micrograms)
        return weights.count > names ? [.infinity] : weights
    }
}
