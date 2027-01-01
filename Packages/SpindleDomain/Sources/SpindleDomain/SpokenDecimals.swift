/// What is said after the decimal point.
extension SpokenText {
    /// "Five" is 0.5, "two five" and "twenty five" are 0.25, and "zero five" is 0.05.
    static func decimals(at start: Int, in tokens: [Token]) -> (Double, Int)? {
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
        if let quarter = quarter(at: index, in: tokens) {
            return (quarter, index + 2)
        }
        guard let (value, end) = words(at: index, in: tokens), value < 100 else { return nil }
        return (String(Int(value)), end)
    }

    /// Only a quarter is read digit by digit, because "point five eight" may go on with the reps.
    private static func quarter(at index: Int, in tokens: [Token]) -> String? {
        guard
            index + 1 < tokens.count,
            let first = values[tokens[index].word], let second = values[tokens[index + 1].word]
        else { return nil }
        let digits = "\(first)\(second)"
        return ["25", "75"].contains(digits) ? digits : nil
    }
}
