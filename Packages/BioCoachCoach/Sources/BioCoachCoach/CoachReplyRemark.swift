import Foundation

/// Finds words meant for the reader among OpenUI source.
enum CoachReplyRemark {
    private static let call = #"^\s*(\$?\w+\s*=\s*)?[@$]?\w+\("#

    /// Source never has two words side by side outside a string. A component call that forgot its quotes
    /// does, but only between its brackets, so it stays source and nobody sees raw code.
    static func isSentence(_ line: String) -> Bool {
        matches(bare(line, atTopLevel: matches(line, call)), #"[\p{L}\d]\s+\p{L}"#)
    }

    /// Puts whatever follows a finished component call on a line of its own.
    static func split(_ line: String) -> [String] {
        guard matches(line, call) else { return [line] }
        var scan = BracketScan()
        let bytes = line.utf8
        for index in bytes.indices {
            let depth = scan.depth
            scan.read(bytes[index])
            guard scan.depth == 0, depth > 0 else { continue }
            let rest = line[bytes.index(after: index)...]
            let words = rest.drop(while: \.isWhitespace)
            if words.startIndex > rest.startIndex, words.first?.isLetter == true {
                return [String(line[...index]), String(words)]
            }
        }
        return [line]
    }

    /// The line without strings and comments, and without what is between brackets if `atTopLevel`.
    static func bare(_ line: String, atTopLevel: Bool = false) -> String {
        var scan = BracketScan()
        var kept: [UInt8] = []
        for byte in line.utf8 {
            let isInside = scan.isInString || (atTopLevel && scan.depth > 0)
            scan.read(byte)
            guard !isInside else { continue }
            if byte == UInt8(ascii: "/"), kept.last == byte {
                kept.removeLast()
                break
            }
            kept.append(byte)
        }
        return String(bytes: kept, encoding: .utf8) ?? line
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
