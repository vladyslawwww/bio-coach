/// Counts open brackets outside strings.
///
/// Reads bytes, not characters: an accent can join a quote or bracket into one character and hide it.
struct BracketScan {
    private(set) var depth = 0
    /// Whether the last line read ended inside a string.
    private(set) var isInString = false
    private(set) var isDamaged = false
    private var isEscaped = false

    static func isBalanced(_ lines: [String]) -> Bool {
        var scan = Self()
        lines.forEach { scan.read($0) }
        return scan.depth == 0 && !scan.isDamaged
    }

    mutating func read(_ line: String) {
        isInString = false
        isEscaped = false
        for byte in line.utf8 {
            read(byte)
        }
        isDamaged = isDamaged || isInString
    }

    mutating func read(_ byte: UInt8) {
        guard isInString else {
            readCode(byte)
            return
        }
        if byte == UInt8(ascii: "\""), !isEscaped {
            isInString = false
        }
        isEscaped = byte == UInt8(ascii: "\\") && !isEscaped
    }

    private mutating func readCode(_ byte: UInt8) {
        switch byte {
        case UInt8(ascii: "\""): isInString = true
        case UInt8(ascii: "("), UInt8(ascii: "["), UInt8(ascii: "{"): depth += 1
        case UInt8(ascii: ")"), UInt8(ascii: "]"), UInt8(ascii: "}"): depth -= 1
        default: break
        }
        isDamaged = isDamaged || depth < 0
    }
}
