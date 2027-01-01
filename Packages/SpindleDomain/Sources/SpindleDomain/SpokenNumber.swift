/// Numbers said as words, in English, Polish and Ukrainian.
extension SpokenText {
    /// Turns "eighty two and a half" and "82 i pół" into one number.
    static func joiningNumbers(_ tokens: [Token]) -> [Token] {
        var joined: [Token] = []
        var index = 0
        while index < tokens.count {
            guard let (number, end) = number(at: index, in: tokens) else {
                joined.append(tokens[index])
                index += 1
                continue
            }
            let raw = tokens[index ..< end].map(\.raw).joined(separator: " ")
            joined.append(Token(raw: raw, word: raw, number: number))
            index = end
        }
        return joined
    }

    private static func number(at start: Int, in tokens: [Token]) -> (Double, Int)? {
        let whole: (value: Double, end: Int)
        if let digits = tokens[start].number {
            whole = (digits, start + 1)
        } else if let spoken = hundredAndUnit(at: start, in: tokens) ?? words(at: start, in: tokens) {
            whole = spoken
        } else {
            return nil
        }
        if let part = parts.first(where: { starts(with: $0.words, at: whole.end, in: tokens) }) {
            return (whole.value + part.value, whole.end + part.words.count)
        }
        if
            whole.end + 1 < tokens.count, points.contains(tokens[whole.end].word),
            let (fraction, end) = decimals(at: whole.end + 1, in: tokens)
        {
            return (whole.value + fraction, end)
        }
        return whole
    }

    /// "One oh five" is 105.
    private static func hundredAndUnit(at start: Int, in tokens: [Token]) -> (value: Double, end: Int)? {
        guard
            start + 2 < tokens.count, ["oh", "o"].contains(tokens[start + 1].word),
            let hundreds = values[tokens[start].word], let unit = values[tokens[start + 2].word],
            (1 ... 9).contains(hundreds), (1 ... 9).contains(unit)
        else { return nil }
        return (Double(hundreds * 100 + unit), start + 3)
    }

    /// Hundreds, then tens, then units. "Eight two" stays two numbers.
    static func words(at start: Int, in tokens: [Token]) -> (value: Double, end: Int)? {
        var total = 0
        var smallest = Int.max
        var index = start
        while index < tokens.count {
            let word = tokens[index].word
            if word == "hundred", total < 10 {
                total = max(total, 1) * 100
                smallest = 100
            } else if let value = values[word], fits(value, below: smallest) {
                total += value
                smallest = value
            } else if
                word == "and", smallest == 100, index + 1 < tokens.count,
                values[tokens[index + 1].word] != nil
            {
                // "One hundred and two".
            } else {
                break
            }
            index += 1
        }
        // "One arm row" names an exercise.
        guard index > start, index >= tokens.count || tokens[index].word != "arm" else { return nil }
        return (Double(total), index)
    }

    private static func fits(_ value: Int, below smallest: Int) -> Bool {
        switch smallest {
        case Int.max: true
        case 100...: value < 100
        case 20 ..< 100: value < 10 && value > 0
        default: false
        }
    }

    private static func starts(with phrase: [String], at index: Int, in tokens: [Token]) -> Bool {
        index + phrase.count <= tokens.count
            && zip(phrase, tokens[index...]).allSatisfy { $0 == $1.word }
    }
}
