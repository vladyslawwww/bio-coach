/// Words around the numbers of a set, folded as `SpokenText` folds them.
extension SpokenSetReading {
    static let kilograms = ["kg", "kgs", "kilo", "kilos", "kilogram", "кг", "кіло", "кілограм"]
    static let pounds = ["lb", "lbs", "pound", "funt", "funty", "funtow", "фунт", "фунтів", "фунти"]
    static let repetitions = [
        "rep", "reps", "repetition", "powtorze", "powtorek", "raz", "razy", "повтор", "раз", "рази", "разів",
    ]
    static let sets = ["set", "sets", "seria", "serie", "serii", "підхо", "сет", "сети", "серії"]
    static let reserve: Set = [
        "reserve", "tank", "rir", "zapasie", "zapasu", "zapas", "rezerwie", "запасі", "запас", "запасу",
        "резерві",
    ]
    static let beforeReps: Set = ["for", "x", "by", "times", "na", "po", "на", "по"]
    static let beforeLoad: Set = ["at", "with", "z", "przy", "з", "із"]
    static let fillers = beforeReps.union(beforeLoad).union([
        "i", "did", "just", "log", "of", "and", "then", "next", "set", "kg", "zrobilem", "zrobilam", "zapisz",
        "dodaj",
        "seria", "serie", "w", "зробив", "зробила", "запиши", "додаи", "сет", "підхід", "в", "у", "і",
    ])
}
