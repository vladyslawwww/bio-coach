/// The numbers of a set and the words that join them, one letter per token, so a whole phrase can be compared
/// with the ways people say a set.
struct SpokenSetShape {
    /// n number, k weight unit, r word for reps, x "for", s "by", a "at", c "and", - pause, w other word,
    /// ? anything unreadable.
    private let letters: String
    private let values: [Double]
    /// Tokens that hold a number and do not name something, as in "45 degree leg press" or "30 seconds".
    let numberIndices: [Int]

    init(_ tokens: [SpokenText.Token]) {
        var letters = ""
        var values: [Double] = []
        var indices: [Int] = []
        let words = tokens.map(\.word)
        for index in tokens.indices {
            let next = index + 1 < tokens.count ? words[index + 1] : ""
            let letter: Character
            if let number = tokens[index].number {
                let isNumber = next.isEmpty || SpokenSetReading.isUnit(next) || tokens[index + 1]
                    .number != nil
                    || SpokenSetReading.fillers.contains(next) || next == SpokenText.Token.unknown.word
                let isPiece = tokens[index].raw.count > 1 && tokens[index].raw.hasPrefix("0")
                    && tokens[index].raw.allSatisfy(\.isNumber)
                letter = isPiece ? "?" : isNumber ? "n" : "w"
                if isNumber {
                    indices.append(index)
                }
                if letter == "n" {
                    let isPounds = SpokenSetReading.isPounds(next)
                    values.append(isPounds ? number * 0.45359237 : number)
                }
            } else {
                let after = index + 1 < tokens.count ? tokens[index + 1].number : nil
                let isAfterNumber = index > 0 && tokens[index - 1].number != nil
                // A zero left over between numbers is a piece of one, and "8 to 10" is neither.
                let isUnclear = SpokenText.zeros.contains(words[index])
                    || (after != nil && SpokenSetReading.range.contains(words[index]))
                letter = isAfterNumber && isUnclear
                    ? "?" : Self.letter(for: words[index], isBeforeNumber: after != nil)
            }
            // A pause or filler says nothing twice.
            if letter != "-" || (letters.last != "-" && !letters.isEmpty) {
                letters.append(letter)
            }
        }
        self.letters = letters
        self.values = values
        numberIndices = indices
    }

    private static func letter(for word: String, isBeforeNumber: Bool) -> Character {
        typealias Words = SpokenSetReading
        if word == SpokenText.Token.unknown.word || isBeforeNumber && ["minus", "мінус"].contains(word) {
            return "?"
        }
        if Words.isKilograms(word) || Words.isPounds(word) {
            return "k"
        }
        // "80 razy 8" is 80 x 8, and "8 razy" is 8 reps.
        if isBeforeNumber, word == "times" || word == "razy" {
            return "s"
        }
        if word == "times" || Words.isRepetitions(word) {
            return "r"
        }
        if Words.betweenSetsAndReps.contains(word) {
            return "s"
        }
        if Words.beforeReps.contains(word) {
            return "x"
        }
        if Words.beforeLoad.contains(word) {
            return "a"
        }
        if ["and", "i", "і", "plus"].contains(word), isBeforeNumber {
            return "c"
        }
        return word.isEmpty || Words.fillers.contains(word) ? "-" : "w"
    }

    /// What the numbers say. Both are nil when the phrase has no known shape or reads in two ways.
    func numbers(isBodyweight: Bool) -> (load: Double?, reps: Double?) {
        let trimmed = withoutName.drop { "wc-".contains($0) }.reversed().drop { "wxsac-".contains($0) }
            .reversed()
        let shape = String(trimmed)
        switch values.count {
        case 1: return one(shape, isBodyweight: isBodyweight)
        case 2: return two(shape)
        case 3 where shape.wholeMatch(of: /a?nk[-c]?nsnr?/) != nil && values[1] <= 10:
            // "80 kg 3 x 8" logs one set of eight.
            return (values[0], values[2])
        case 3 where shape.wholeMatch(of: /nsnr?[-c]?(ank?|nk)/) != nil && values[0] <= 10:
            return (values[2], values[1])
        default: return (nil, nil)
        }
    }

    /// The letters after the exercise's name, whose own "na" or "with" joins no numbers: "Wyciskanie na
    /// ławce".
    private var withoutName: Substring {
        let name = letters.prefix { $0 != "n" }
        guard !name.contains("?"), let end = name.lastIndex(of: "w") else { return letters[...] }
        return letters[letters.index(after: end)...]
    }

    private func one(_ shape: String, isBodyweight: Bool) -> (load: Double?, reps: Double?) {
        let value = values[0]
        if shape.wholeMatch(of: /a?nk|an/) != nil {
            return (value, nil)
        }
        // The recogniser writes "eighty, eight reps" as "88 reps".
        let isMaybeTwo = value > 20 && value.truncatingRemainder(dividingBy: 10) != 0 && !isBodyweight
        if shape.wholeMatch(of: /[xs]nr?/) != nil || (shape.wholeMatch(of: /nr/) != nil && !isMaybeTwo) {
            return (nil, value)
        }
        return (nil, nil)
    }

    private func two(_ shape: String) -> (load: Double?, reps: Double?) {
        let (first, second) = (values[0], values[1])
        if shape.wholeMatch(of: /a?nk[-c]*[xs]?nr|a?nk[-c]?[xs]?n/) != nil {
            return (first, second)
        }
        if shape.wholeMatch(of: /[xs]?nr[-c]*a?nk|[xs]n-?a?nk|[xs]?nr?-?ank/) != nil {
            return (second, first)
        }
        // Without units the order is a guess when "8 po 80" has far more reps than weight.
        let isLikely = { (load: Double, reps: Double) in reps <= 30 || load >= reps }
        if shape.wholeMatch(of: /a?n-?[xs]nr?/) != nil {
            // "3 by 8" is three sets of eight, and "10 x 10" may be ten.
            if shape.contains("s"), first <= 6 || first <= 10 && second <= first {
                return (nil, second)
            }
            // "10 po 20" may also be ten reps of 20 kg.
            let isClear = shape.contains("s") ? first >= second : isLikely(first, second)
            return isClear ? (first, second) : (nil, nil)
        }
        if shape.wholeMatch(of: /[xs]?nr?-?an/) != nil {
            return isLikely(second, first) ? (second, first) : (nil, nil)
        }
        // "80, 8 reps". Two small numbers may be one in pieces.
        if shape.wholeMatch(of: /n-?nr/) != nil, first >= 10, first > second {
            return (first, second)
        }
        return (nil, nil)
    }
}
