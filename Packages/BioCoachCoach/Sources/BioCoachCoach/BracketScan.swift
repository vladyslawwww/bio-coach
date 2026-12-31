/// Counts open brackets outside strings.
struct BracketScan {
    private(set) var depth = 0
    /// Whether the last line read ended inside a string.
    private(set) var isInString = false
    private(set) var isDamaged = false

    static func isBalanced(_ lines: [String]) -> Bool {
        var scan = Self()
        lines.forEach { scan.read($0) }
        return scan.depth == 0 && !scan.isDamaged
    }

    mutating func read(_ line: String) {
        isInString = false
        var isEscaped = false
        for character in line {
            if isInString {
                if character == "\"", !isEscaped {
                    isInString = false
                }
                isEscaped = character == "\\" && !isEscaped
            } else {
                readCode(character)
            }
        }
        isDamaged = isDamaged || isInString
    }

    private mutating func readCode(_ character: Character) {
        switch character {
        case "\"": isInString = true
        case "(", "[", "{": depth += 1
        case ")", "]", "}": depth -= 1
        default: break
        }
        isDamaged = isDamaged || depth < 0
    }
}
