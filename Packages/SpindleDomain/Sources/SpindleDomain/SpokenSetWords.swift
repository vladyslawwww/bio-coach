/// Words around the numbers of a set, folded as `SpokenText` folds them.
extension SpokenSetReading {
    static let beforeReps: Set = ["for", "x", "by", "of", "times", "na", "po", "на", "по"]
    static let betweenSetsAndReps: Set = ["x", "by", "po", "по"]
    static let beforeLoad: Set = ["at", "with", "z", "przy", "з", "із"]
    static let added: Set = ["plus", "плюс"]
    static let failure: Set = ["failure", "upadku", "відмови"]
    static let almost: Set = [
        "close",
        "almost",
        "nearly",
        "near",
        "next",
        "prawie",
        "blisko",
        "маиже",
        "близько",
    ]
    static let bodyweight: Set = [
        ["bodyweight"], ["body", "weight"], ["bez", "obciazenia"], ["bez", "ciezaru"], ["без", "ваги"],
    ]
    static let reserve: Set = [
        "reserve", "tank", "rir", "zapasie", "zapasu", "zapas", "rezerwie", "запасі", "запас", "запасу",
        "резерві",
    ]
    static let fillers = beforeReps.union(beforeLoad).union([
        "i", "did", "just", "log", "and", "then", "next", "set", "zrobilem", "zrobilam", "zapisz", "dodaj",
        "seria", "serie", "w", "зробив", "зробила", "запиши", "додаи", "сет", "підхід", "в", "у", "і",
    ])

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
        fits(word, ["set", "sets", "seria", "serie", "serii", "підхо", "сет", "сети", "серії"])
    }

    /// Short forms must match whole: "rep" is not the start of "reply".
    private static func fits(_ word: String, _ prefixes: [String]) -> Bool {
        prefixes.contains { $0.count <= 4 ? word == $0 : word.hasPrefix($0) }
    }
}
