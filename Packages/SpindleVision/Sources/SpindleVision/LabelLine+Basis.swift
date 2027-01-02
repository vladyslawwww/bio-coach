/// What the amounts of a row are measured against, and what the named substance is a part of.
extension LabelLine {
    /// The quantities an amount is stated for.
    var bases: [LabelQuantity] {
        describesPack || describesPer100 ? [] : LabelQuantity.bases(in: withoutMentions)
    }

    /// The quantities taken at once.
    var servings: [LabelQuantity] {
        describesIntake && bases.isEmpty ? LabelQuantity.all(in: withoutMentions) : []
    }

    /// "Omega 3 capsules" are not three capsules.
    private var withoutMentions: String {
        SupplementSubstance.mentions(in: text).reversed().reduce(into: text) { text, mention in
            text.replaceSubrange(mention.range, with: ";")
        }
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
        guard mentions.isEmpty, !LabelAmount.all(in: text).isEmpty else { return false }
        return unknownWords.contains { own in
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

    /// The weights of EPA and DHA in the row, whichever side of the name they stand on.
    var acidMicrograms: [Double] {
        guard
            mentions.isEmpty,
            contains(#"(?<!\p{L})(?:epa|dha|епк|епа|дгк|дга)(?!\p{L})"#) else { return [] }
        return LabelAmount.all(in: text).compactMap(\.micrograms)
    }
}
