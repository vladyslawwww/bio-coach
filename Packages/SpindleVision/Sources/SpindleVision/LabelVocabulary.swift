/// Words that may stand in a row with a dose without changing what the dose means. Everything is folded as in
/// `LabelText.folded`.
enum LabelVocabulary {
    /// One thing to swallow or measure.
    static let units = [
        "tablet|таблет|kaps|caps|капсул|softgel|pill|pigul|пігул|lozenge|pastyl|пастил",
        "drop|kropl|крапл|gumm|zelk|zuj|chew|жуи|желе|scoop|miark|мірн|sachet|saszet|саше|стік|stick",
        "ampul|ампул|spray|спре|sztuk|штук|piece",
    ].joined(separator: "|")

    static let salts = #"(?<!\p{L})\p{L}*(?:"# + saltNames + ")"

    /// Whether every word is a known one. `text` no longer holds the substances and amounts.
    static func knowsAllWords(in text: String) -> Bool {
        !LabelText.contains(#"(?<!\p{L})(?!(?:\#(words))(?!\p{L}))\p{L}+"#, in: text)
    }

    private static let saltNames = [
        "citrat|cytrynian|цитрат|oxide|tlen|оксид|glycinat|glicynian|гліцинат|chlor|хлорид",
        "malat|jablczan|малат|taurat|taurynian|таурат|sul[fp]h?at|siarczan|сульфат",
        "carbonat|weglan|карбонат|gluconat|glukonian|глюконат|picolinat|pikolinian|піколінат",
        "threonat|treonian|треонат|lactat|mleczan|лактат|fumarat|fumaran|фумарат|iodide|jodek|иодид",
    ].joined(separator: "|")

    /// "Weight", "shell", "equivalent" and other words that give a number another meaning are left out on
    /// purpose.
    private static let words = [
        #"(?:\#(units))\p{L}*|\p{L}*(?:\#(saltNames))\p{L}*"#,
        #"(?:serving|porcj|порці|dawk|dose|доз)\p{L}*|size|wielkosc|розмір"#,
        "per|in|of|a|the|and|with|as|from|each|every|one|contains|provides|amount|including|daily|day",
        "w|we|na|i|z|ze|o|oraz|jako|tym|jedn(?:a|ej|ym)|kazd(?:a|ej|ym)|zawiera|ilosc|dzien(?:na|nie|nej)?",
        "postaci|formie|form|в|у|на|та|і|з|із|зі|як|одн(?:а|іи|ому)|кожн(?:а|іи)|містить|кількість|день|добу",
        "вигляді|формі|dv|nrv|rws|rda|ri|active|elemental|aktywn(?:y|a|ego)",
        #"su(?:p)?plement\p{L}*|diet\p{L}*|дієт\p{L}*|добавк\p{L}*|food"#,
        #"extract|ekstrakt\p{L}*|екстракт\p{L}*"#,
        #"monohydrat\p{L}*|моногідрат\p{L}*|hcl|root|korze\p{L}*|корен\p{L}*|powder|prosz\p{L}*|порош\p{L}*"#,
        "high|extra|super|ultra|mega|max|forte|strong|strength|premium|pure|micronized|natural|vegan|complex",
        #"(?:chole|холе)\p{L}*|(?:methyl|cyano|metylo|cyjano)\p{L}*|ascorbic|acid|kwas\p{L}*|askorbin\p{L}*"#,
    ].joined(separator: "|")
}
