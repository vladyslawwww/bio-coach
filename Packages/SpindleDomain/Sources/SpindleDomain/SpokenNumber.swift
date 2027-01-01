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
        } else if let spoken = words(at: start, in: tokens) {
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

    /// Hundreds, then tens, then units. "Eight two" stays two numbers.
    private static func words(at start: Int, in tokens: [Token]) -> (value: Double, end: Int)? {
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

    /// "Five" is 0.5, "two five" and "twenty five" are 0.25, and "zero five" is 0.05.
    private static func decimals(at start: Int, in tokens: [Token]) -> (Double, Int)? {
        var zeros = ""
        var index = start
        while index < tokens.count, Self.zeros.contains(tokens[index].word) || tokens[index].raw == "0" {
            zeros += "0"
            index += 1
        }
        guard let (digits, end) = decimalDigits(at: index, in: tokens) else {
            return zeros.isEmpty ? nil : (0, index)
        }
        return Double("0." + zeros + digits).map { ($0, end) }
    }

    private static func decimalDigits(at index: Int, in tokens: [Token]) -> (String, Int)? {
        guard index < tokens.count else { return nil }
        let digits = tokens[index].raw
        if digits.allSatisfy(\.isNumber) {
            return (digits, index + 1)
        }
        // Only a quarter is read digit by digit, because "point five eight" may go on with the reps.
        for quarter in [(2, 5), (7, 5)] where index + 1 < tokens.count {
            if values[tokens[index].word] == quarter.0, values[tokens[index + 1].word] == quarter.1 {
                return ("\(quarter.0)\(quarter.1)", index + 2)
            }
        }
        guard let (value, end) = words(at: index, in: tokens), value < 100 else { return nil }
        return (String(Int(value)), end)
    }

    private static func starts(with phrase: [String], at index: Int, in tokens: [Token]) -> Bool {
        index + phrase.count <= tokens.count
            && zip(phrase, tokens[index...]).allSatisfy { $0 == $1.word }
    }
}
