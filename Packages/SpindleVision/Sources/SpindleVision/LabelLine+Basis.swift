/// What the amounts of a row are measured against, and what the named substance is a part of.
extension LabelLine {
    /// How much of the product the row talks about, without the pack.
    var quantities: Set<LabelQuantity> {
        describesPack ? [] : Set(LabelQuantity.all(in: withoutDoses, isIntake: describesIntake))
    }

    /// What is taken by weight: "Take 200 mg daily" does not go with "Per 1 g".
    var gramsTaken: Set<Double> {
        guard describesIntake, !statesContent else { return [] }
        return Set(LabelAmount.all(in: text).compactMap(\.micrograms).map { $0 / 1_000_000 })
    }

    /// A volume alone can be the bottle, so it need not be the serving. A few millilitres are not. A weight
    /// small enough to be a serving is no pack.
    var mayBePack: Bool {
        LabelQuantity.isBare(withoutDoses) && !LabelQuantity.statesBasis(in: withoutDoses)
            && !text.contains("%")
            && quantities.allSatisfy { $0.unit == "ml" && $0.count > 5 }
    }

    /// "% DV", "% Daily Value" or "RWS*" alone above a column of a table.
    var isShareHeading: Bool {
        contains(#"^%\D*$|^(?:dv|nrv|rws|rda|ri|днс|daily value)\W*$"#)
    }

    /// "Omega 3 capsules" are not three capsules, "5 mg tablets" are not five, and "Creatine 3 g" is a dose.
    private var withoutDoses: String {
        let named = SupplementSubstance.mentions(in: text).reversed().reduce(into: text) { text, mention in
            text.replaceSubrange(mention.range, with: ";")
        }
        // "Take 10 g creatine daily" is a serving, and so is "Serving size: 500 mg".
        let isPer = #"(?:per|for|na|dla|w|в|у|на|для)"#
        let doses = #";:?(?: (?!\#(isPer) )\p{L}+){0,3} ?\(?\d+(?:[.,]\d+)? ?(?:g|г)(?!\p{L})"#
            + #"|\d+(?:[.,]\d+)? ?(?:g|г) ;"#
        let stated = describesTaking || describesIntake && !statesContent
            ? named : named.replacingOccurrences(of: doses, with: ";", options: .regularExpression)
        let weighed = LabelText.ranges(
            #"(?:serving size|porcja|порція|\#(isPer)):? ?(\d+(?:[.,]\d+)?) ?(?:mg|мг)(?!\p{L})"#, in: stated
        ).last.flatMap { groups in
            groups[1].flatMap { Double(stated[$0].replacingOccurrences(of: ",", with: ".")) }
        }
        return LabelAmount.removingSmall(from: stated) + (weighed.map { " (\($0 / 1000) g)" } ?? "")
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

    /// The weights of EPA and DHA in the row, whichever side of the name they stand on. Both names with one
    /// weight are their sum.
    var acids: [(name: String, micrograms: Double)] {
        let names = LabelText.matches(#"(?<!\p{L})(?:(epa|епк|епа)|(dha|дгк|дга))(?!\p{L})"#, in: text)
            .map { $0[1].isEmpty ? "DHA" : "EPA" }
        let weights = LabelAmount.all(in: text).compactMap(\.micrograms)
        guard mentions.isEmpty, !names.isEmpty, !weights.isEmpty else { return [] }
        if weights.count < names.count {
            return [("both", weights.reduce(0, +))]
        }
        // "EPA + DHA 300 mg 600 mg" has two columns for their sum.
        if contains(
            #"(?:epa|епк|епа|dha|дгк|дга) ?(?:[+&/]|and|i|та|і) ?(?:epa|епк|епа|dha|дгк|дга)[^\d]*\d"#
        ) {
            return weights.map { ("both", $0) }
        }
        // More weights than names are columns. They end up as two weights of one name.
        return weights.enumerated().map { (names[$0.offset * names.count / weights.count], $0.element) }
    }
}
