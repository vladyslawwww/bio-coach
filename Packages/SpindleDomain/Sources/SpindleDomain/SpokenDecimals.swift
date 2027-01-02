/// What is said after the decimal point.
extension SpokenText {
    /// "Five" is 0.5, "two five" and "twenty five" are 0.25, and "zero five" is 0.05.
    /// Every number in a row belongs to the decimals, except one with its own word for reps:
    /// "point five eight reps" is 0.5 and then 8 reps.
    static func decimals(at start: Int, in tokens: [Token]) -> (Double, Int)? {
        var groups: [(digits: String, end: Int)] = []
        var index = start
        while let group = digits(at: index, in: tokens) {
            groups.append(group)
            index = group.end
        }
        let isQuarter = ["25", "75"].contains(groups.map(\.digits).joined())
        if
            groups.count > 1, !isQuarter, index < tokens.count,
            SpokenSetReading.isRepetitions(tokens[index].word)
        {
            groups.removeLast()
        }
        guard let end = groups.last?.end, let value = Double("0." + groups.map(\.digits).joined()) else {
            return nil
        }
        return (value, end)
    }

    private static func digits(at index: Int, in tokens: [Token]) -> (digits: String, end: Int)? {
        guard index < tokens.count else { return nil }
        if zeros.contains(tokens[index].word) {
            return ("0", index + 1)
        }
        if tokens[index].number != nil {
            return tokens[index].raw.allSatisfy(\.isNumber) ? (tokens[index].raw, index + 1) : nil
        }
        guard let (value, end) = words(at: index, in: tokens), value < 100 else { return nil }
        return (String(Int(value)), end)
    }
}
