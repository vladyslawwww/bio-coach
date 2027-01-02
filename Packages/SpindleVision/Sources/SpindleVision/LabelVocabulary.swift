/// Words that may stand in a row with a dose without changing what the dose means. Everything is folded as in
/// `LabelText.folded`.
enum LabelVocabulary {
    /// One thing to swallow or measure.
    static let units = swallowed
        + "|drop|krop(?:l|el)|крап(?:л|ел)|scoop|miark|мірн"
        + "|teaspoon|tablespoon|tsp|tbsp|lyzecz|lyzk|lyzek|чаин|столов|ложк|ложок"
        + "|sachet|saszet|саше|стік|stick|ampul|ампул|spray|спре"

    /// Units that weigh more than what they hold.
    static let swallowed = [
        "(?<!\\p{L})tab(?:let|[ls]?(?!\\p{L}))|(?<!\\p{L})таб(?:лет|л?(?!\\p{L}))",
        "kaps|caps|капс|softgel|pill|pigul|пігул|lozenge|pastyl|пастил",
        "gumm|zelk|zelek|zuj|chew|жуи|желе|szt|шт|piece",
    ].joined(separator: "|")

    static let severalInWords = countsInWords.map(\.words).joined(separator: "|")

    /// Zero stands for a number the word does not say.
    static let countsInWords: [(count: Double, words: String)] = [
        (2, "two|couple|pair|dwie|dwa|dwoch|dwach|para|pary|дві|два|двох|пара|пари"),
        (3, "three|trzy|trzech|три|трьох"), (4, "four|cztery|czterech|чотири|чотирьох"),
        (5, "five|piec|п['’]?ять"), (6, "six|szesc|шість"), (7, "seven"), (8, "eight"), (9, "nine"),
        (10, "ten"), (0, "few|kilka|кілька"),
    ]

    /// What a substance is made from, as written in brackets after it.
    static let sources = salts + #"|ascorb|askorbin|аскорбін|pantoth|pantoten|пантотен"#

    /// Words before the part of a salt that counts.
    static let including = #"(?<!\p{L})(?:including|incl|inc|of which|w tym"#
        + #"|[ув] тому числі|в т\.? ?ч\.?)(?!\p{L})"#

    /// "100% NRV", "RWS: 250 %".
    static let dailyShare = #"(?:(?:\#(references))\*{0,3}:? ?)?"#
        + #"\d+(?:[.,]\d+)? ?%\*{0,3}(?: ?(?:\#(references))(?!\p{L}))?"#

    private static let references = "dv|nrv|rws|rda|ri|днс"

    static let salts = #"(?<!\p{L})\p{L}*(?:"# + saltNames + ")"

    /// Tablet fillers that name a mineral nobody takes them for: "magnesium stearate", "sole magnezowe kwasów
    /// tłuszczowych".
    static let fillers = [
        #"(?:(?:magnes|magnez|calci|wapn|магні|кальці)\p{L}* )?(?:\#(fillerNames))\p{L}*"#
            + #"(?: (?:magnes|magnez|calci|wapn|магні|кальці)\p{L}*)?"#,
        #"(?:magnesium |calcium )?salts of (?:\p{L}+ )?fatty acids"#,
        #"(?:sole|soli) (?:magnez|wapn)\p{L}* kwasow tluszczowych"#,
        #"(?:магніє|кальціє)?в?\p{L}* ?солі (?:(?:магні|кальці)\p{L}* )?жирних кислот"#,
    ].joined(separator: "|")

    private static let fillerNames = "stearat|stearyn|стеарат|silicat|krzemian|силікат|стеаринов"

    /// Names of a form of one substance that carry a number: "KSM-66", "MK-7".
    static let forms = #"(?<!\p{L})(?:ksm ?-? ?66|mk ?-? ?[47]|sensoril|creapure)(?![\p{L}\d])"#

    /// Whether every word is a known one. `text` no longer holds the substances and amounts.
    static func knowsAllWords(in text: String) -> Bool {
        unknownWords(in: text).isEmpty
    }

    static func unknownWords(in text: String) -> [Range<String.Index>] {
        LabelText.ranges(#"(?<!\p{L})(?!(?:\#(words))(?!\p{L}))\p{L}+"#, in: text).compactMap(\.[0])
    }

    /// Words that join another thing to a product.
    static let links = "with|and|plus|contains|provides|z|ze|i|o|oraz|zawiera|з|із|зі|та|і|містить"

    /// A name without the words for a kind of the same substance, such as "liposomal" or "marine".
    static func withoutKinds(_ text: String) -> String {
        text.replacingOccurrences(
            of: #"(?<!\p{L})(?:\#(kinds))(?!\p{L})"#, with: " ", options: .regularExpression
        )
    }

    private static let kinds = [
        "max|plus|pro|sport|gold|basic|kids|junior|advanced|essential|organic|bio|liquid|plyn",
        "slow|sustained|timed|fast|rapid|release|acting|gentle|buffered|hydroly[sz]ed|isolate|concentrate",
        #"liposom\p{L}*|chelat\p{L}*|hydrolizat\p{L}*|hydrolizowan\p{L}*|buforowan\p{L}*|morsk\p{L}*"#,
        #"marine|bovine|beef|wolow\p{L}*|naturaln\p{L}*|ліпосом\p{L}*|хелат\p{L}*|морськ\p{L}*|рідк\p{L}*"#,
    ].joined(separator: "|")

    private static let saltNames = [
        "citrat|cytrynian|цитрат|oxide|tlen|оксид|glycinat|glicynian|гліцинат|chlor|хлорид",
        "malat|jablczan|малат|taurat|taurynian|таурат|sul[fp]h?at|siarczan|сульфат",
        "carbonat|weglan|карбонат|gluconat|glukonian|глюконат|picolinat|pikolinian|піколінат",
        "orotat|оротат|phosphat|fosforan|фосфат|aspart|asparag|аспарт|ascorbat|askorbinian|аскорбат",
        "threonat|treonian|треонат|lactat|mleczan|лактат|fumarat|fumaran|фумарат|iodide|jodek|иодид",
    ].joined(separator: "|")

    /// "Weight", "shell", "equivalent", "max" and other words that give a number another meaning are left out
    /// on
    /// purpose.
    private static let words = [
        #"(?:\#(units))\p{L}*|\p{L}*(?:\#(saltNames))\p{L}*"#,
        #"(?:serving|porcj|порці|dawk|dose|доз)\p{L}*|size|wielkosc|розмір"#,
        "per|in|of|a|the|and|with|as|from|each|every|one|contains|provides|amount|including|daily|day",
        "w|we|na|i|z|ze|o|oraz|jako|tym|jedn(?:a|ej|ym)|kazd(?:a|ej|ym)|zawiera|ilosc|dzien(?:na|nie|nej)?",
        "postaci|formie|form|в|у|на|та|і|з|із|зі|як|одн(?:а|іи|ому)|кожн(?:а|іи)|містить|кількість|день|добу",
        "вигляді|формі|active|elemental|aktywn(?:y|a|ego)",
        #"su(?:p)?plement\p{L}*|diet\p{L}*|дієт\p{L}*|добавк\p{L}*|food"#,
        #"кислот\p{L}*|rosea"#,
        #"extract|ekstrakt\p{L}*|екстракт\p{L}*"#,
        #"monohydrat\p{L}*|моногідрат\p{L}*|hcl|root|korze\p{L}*|корен\p{L}*|powder|prosz\p{L}*|порош\p{L}*"#,
        "high|extra|super|ultra|mega|forte|strong|strength|premium|pure|micronized|natural|vegan|complex",
        #"(?:chole|холе)\p{L}*|(?:methyl|cyano|metylo|cyjano)\p{L}*|ascorbic|acid|kwas\p{L}*|askorbin\p{L}*"#,
    ].joined(separator: "|")
}
