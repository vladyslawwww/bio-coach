/// Words around the numbers of a set, folded as `SpokenText` folds them.
extension SpokenSetReading {
    static let beforeReps: Set = ["for", "x", "by", "of", "times", "na", "po", "на", "по"]
    static let betweenSetsAndReps: Set = ["x", "by", "po", "по"]
    static let beforeLoad: Set = ["at", "with", "z", "przy", "з", "із"]
    static let range: Set = ["or", "to", "lub", "albo", "do", "або", "чи", "до"]
    static let added: Set = ["plus", "плюс"]
    static let failure: Set = ["failure", "upadku", "відмови"]
    static let bodyweight: Set = [
        ["bodyweight"], ["body", "weight"], ["bez", "obciazenia"], ["bez", "ciezaru"], ["без", "ваги"],
    ]
    static let reserve: Set = [
        "reserve", "tank", "rir", "zapasie", "zapasu", "zapas", "rezerwie", "запасі", "запас", "запасу",
        "резерві",
    ]
    static let negations: Set = [
        "not", "no", "never", "without", "dont", "didnt", "wasnt", "isnt", "aint",
        "nie", "bez", "brak", "не", "без", "нема", "немає",
    ]
    static let negationBridges: Set = [
        "a", "an", "the", "just", "really", "quite", "even", "jest", "to", "na", "це", "any", "byla", "bylo",
        "byl", "була", "було", "був",
    ]
    static let fillers = beforeReps.union(beforeLoad).union(range).union([
        "i", "did", "just", "log", "and", "then", "next", "set", "zrobilem", "zrobilam", "zapisz", "dodaj",
        "seria", "serie", "w", "it", "was", "це", "зробив", "зробила", "запиши", "додаи", "сет", "підхід",
        "в",
        "у", "і", "plus",
        "плюс",
    ])

    static func isUnit(_ word: String) -> Bool {
        isKilograms(word) || isPounds(word) || isRepetitions(word)
    }

    static func isKilograms(_ word: String) -> Bool {
        fits(word, ["kg", "kgs", "kilo", "kilos", "kilogram", "кг", "кіло", "кілограм"])
    }

    static func isPounds(_ word: String) -> Bool {
        fits(word, ["lb", "lbs", "pound", "funt", "funty", "funtow", "фунт", "фунтів", "фунти"])
    }

    static func isRepetitions(_ word: String) -> Bool {
        fits(word, [
            "rep", "reps", "repetition", "powtorze", "powtorek", "raz", "razy", "повтор", "раз", "рази",
            "разів",
        ])
    }

    static func isSets(_ word: String) -> Bool {
        fits(word, ["set", "sets", "seria", "serie", "serii", "підхо", "підхід", "сет", "сети", "серії"])
    }

    /// Short forms must match whole: "rep" is not the start of "reply".
    private static func fits(_ word: String, _ prefixes: [String]) -> Bool {
        prefixes.contains { $0.count <= 4 ? word == $0 : word.hasPrefix($0) }
    }
}
