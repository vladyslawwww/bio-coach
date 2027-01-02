/// What a row says about how much is taken at once.
extension LabelLine {
    private static let serving = "serving|porcj|порці|dawk|dose|доз"
    /// Words of a row that says how to take the product.
    private static let intake = serving + "|" + taking
    private static let taking = #"(?<!\p{L})(?:take|use|day)(?!\p{L})|daily|adult"#
        + "|morning|evening|dzien|dobe|rano|wiecz"
        + "|przyjm|stosow|zazy[wc]|spozy[wc]|dorosl|день|добу|доросл|ранк|вранці|веч|вжива|прийма|спожива"
    private static let count = #"(?<![\p{L}\d.,])\d{1,4}(?:[.,]\d+)?"#

    private static func parseCount(_ match: [String?]) -> Double? {
        match[0].flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
    }

    /// "100 g", "na 100 gr", "per 100ml". After "per", a 100 of anything but a dose unit is such a column
    /// too.
    var describesPer100: Bool {
        contains(#"(?<!\d)100 ?-?(?:(?:g|gr|г|гр|ml|мл)(?!\p{L})|gram|грам|mil+ilit|мілілітр)"#)
            || contains(#"(?:(?<!\p{L})(?:per|w|na|za|в|у|на)|/) ?100(?![\d.,]*\d)(?! ?(?:%|[mμuм]|iu|ме))"#)
    }

    /// "Serving size", "Take", "Porcja", "Вживати".
    var describesIntake: Bool {
        contains(Self.intake)
    }

    /// Whether the row tells to take the product.
    var describesTaking: Bool {
        contains(Self.taking)
    }

    var describesServing: Bool {
        contains(Self.serving + "|" + LabelVocabulary.units)
    }

    /// Whether any number but 1 is taken at once: "Serving size: 2", "15 gummies daily", "po 2 tabl.".
    var describesSeveralUnits: Bool {
        // The value of "Serving size" can be read as a row of its own.
        !severalUnits.isEmpty || (contains(#"^\d{1,2}$"#) && text != "1")
    }

    /// The numbers but 1 of things to take or that a column is for. A row about taking the product counts as
    /// such unless the number has another known meaning.
    var severalUnits: Set<Double> {
        let rest = withoutKnownNumbers
        let isIntake = contains(Self.intake)
        guard isIntake || contains(LabelVocabulary.units) else { return [] }
        let words = LabelVocabulary.countsInWords.filter {
            LabelText.contains(#"(?<!\p{L})(?:\#($0.words))(?!\p{L})"#, in: rest)
        }.map(\.count)
        let fraction: [Double] = LabelText.contains("[½¼¾⅓⅔]", in: rest) ? [0] : []
        let isDrops = contains("drop|krop(?:l|el)|крап(?:л|ел)")
        let digits = LabelText.matches(Self.count, in: rest).compactMap(Self.parseCount).filter { number in
            // "120 capsules" alone is the pack.
            number != 1 && (isIntake || statesContent || number <= (isDrops ? 99 : 12))
        }
        return Set(words + fraction + digits)
    }

    /// The row without numbers that do not say how many to take.
    private var withoutKnownNumbers: String {
        var raw = text
        for mention in SupplementSubstance.mentions(in: text).reversed() {
            raw.replaceSubrange(mention.range, with: " ; ")
        }
        let times = #"(?:x|times|razy|раз[иі]?)(?!\p{L})"#
        let packs = #"\#(Self.count) (?:servings|porcji|porcje|порці[іи])(?!\p{L})"#
            + #"|(?:servings per container|(?:ilosc|liczba) porcji|кількість порці[іи])[^\d]{0,25}\d+"#
        let known = [
            LabelVocabulary.dailyShare, packs, #"\#(Self.count) ?(?:ml|мл)(?!\p{L})"#,
            // "30 minutes before bed", "for 12 weeks", "powyżej 18 lat".
            #"\#(Self.count)\+? ?(?:min|hour|godz|week|tyg|month|mies|year|lat|хв|год|тиж|міс|рок)"#,
            #"(?:\#(Self.count)|(?<!\p{L})(?:\#(LabelVocabulary.severalInWords))) ?\#(times)"#,
        ]
        return known.reduce(LabelAmount.removingAll(from: raw)) { text, pattern in
            text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
    }

    /// "100 mg per capsule", "w 1 tabletce", "500 mg each".
    var describesOneUnit: Bool {
        contains(LabelVocabulary.units + #"|(?<!\p{L})(?:each|kazd|кожн)"#) && !describesSeveralUnits
    }

    /// A separate single-unit column heading such as "Per tablet", "1 kapsułka | % RWS", or "1 крапля".
    var isOneUnitHeading: Bool {
        guard describesOneUnit else { return false }
        if statesContent {
            return true
        }
        guard amounts.isEmpty else { return false }
        let counts = LabelText.matches(Self.count, in: withoutKnownNumbers).compactMap(Self.parseCount)
        return !counts.isEmpty && counts.allSatisfy { $0 == 1 }
    }

    /// The weight of the serving itself, such as "serving size 0.6 g".
    var describesServingWeight: Bool {
        contains("weight|waga|вага|serving size|wielkosc porcji|розмір порції")
            || contains("(?:" + LabelVocabulary.units + #")\p{L}* ?\("#)
    }

    /// Whether the product is something to swallow, whose shell and filler weigh too.
    var describesSwallowing: Bool {
        contains(LabelVocabulary.swallowed)
    }

    /// The weight of what is swallowed: "2 capsules (1200 mg)", "Porcja 4,8 g (4 kapsułki)". An amount beside
    /// a
    /// number of capsules is their weight unless the row says it is inside them.
    var describesCapsuleWeight: Bool {
        if describesPackWeight {
            return true
        }
        guard describesSwallowing, !statesContent else { return false }
        let isPack = LabelText.matches(Self.count, in: withoutKnownNumbers).compactMap(Self.parseCount)
            .contains { $0 > 12 }
        return !isPack || contains(Self.intake)
    }

    /// The weight of a whole pack beside its count: "60 tablets (18 g)".
    private var describesPackWeight: Bool {
        let pack = #"\#(Self.count) ?(?:\p{L}+ ){0,2}?(?:\#(LabelVocabulary.units))\p{L}*( ?\()?"#
        let packs = LabelText.matches(pack, in: text).filter { groups in
            let isSachet = LabelText.contains("sachet|saszet|саше|стік|stick|ampul|ампул", in: groups[0])
            return (Double(groups[0].prefix { $0.isNumber }) ?? 0) > (isSachet ? 1 : 12)
        }
        guard !packs.isEmpty, !contains(Self.intake) else { return false }
        return packs.contains { $0.last?.isEmpty == false }
            || LabelAmount.all(in: text).contains { $0.unit == .grams }
    }

    /// "1 sachet (5 g)" weighs the sachet, which is the dose only of a product dosed by weight.
    var weighsContainer: Bool {
        contains("(?:" + LabelVocabulary.units + #")\p{L}* ?[(,][^)]*\d ?(?:g|г)(?!\p{L})"#)
            || contains(#"(?:sachet|saszet|саше|стік|stick)\p{L}* ?[(,][^)]*\d ?(?:mg|мг)(?!\p{L})"#)
    }

    /// "200 mg in 1 tablet", "600 mg per serving", "1 kapsułka zawiera 300 mg". Two capsules hold a dose only
    /// when the row names the substance.
    var statesContent: Bool {
        let number = mentions.isEmpty ? "1" : #"\d{1,2}"#
        let one = #"(?:(?:\#(number)|an?|one|the|jedn\p{L}+|одн\p{L}+|kazd\p{L}+|кожн\p{L}+) )?"#
        let container = "(?:" + Self.serving + "|" + LabelVocabulary.units + ")"
        return contains(#"(?:(?<!\p{L})(?:per|in|w|we|na|в|у|на|each|every)|/) ?"# + one + container)
            ||
            contains(
                #"(?<!\p{L})(?:contains|provides|zawiera|містить|each|kazd\p{L}+|кожн\p{L}+)(?!\p{L})"#
            )
    }

    /// Whether the row is the name of one product and nothing unknown. "Quercetin" above "with Vitamin C" and
    /// "Glucosamine & Chondroitin" are not named by the substance this app knows.
    var isTitle: Bool {
        mentions.count == 1 && holdsWholeDose
            && !contains(
                #"^(?:[+&]|(?:with|and|plus|contains|provides|z|ze|i|oraz|zawiera"#
                    + #"|з|із|зі|та|і|містить)(?!\p{L}))"#
            )
    }

    /// Whether the row holds nothing beyond a known brand name.
    var isBrandOnly: Bool {
        let rest = SupplementSubstance.brands.map(\.pattern).reduce(text) { current, pattern in
            current.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        return !text.isEmpty && !rest.contains(where: \.isLetter)
    }

    /// "2000 IU" under the name on the front of a pack. Grams there are the pack.
    var isOnlyADose: Bool {
        LabelAmount.removingAll(from: text).allSatisfy { $0.isWhitespace || "()/".contains($0) }
            && !text.isEmpty
            && amounts.allSatisfy { $0.unit != .grams }
    }
}
