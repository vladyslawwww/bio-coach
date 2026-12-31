import Foundation

/// Tells OpenUI source from sentences, line by line.
enum CoachReplyLine {
    struct Context {
        /// Every bracket in the block closes.
        let isBalanced: Bool
        let isClosed: Bool
        /// More of the block may still stream in.
        let isArriving: Bool
        /// How often each name occurs in the block.
        let nameCounts: [Substring: Int]

        init(body: [String], isClosed: Bool, isArriving: Bool) {
            isBalanced = BracketScan.isBalanced(body.filter { !CoachReplyLine.isSentence($0) })
            self.isClosed = isClosed
            self.isArriving = isArriving
            nameCounts = body.reduce(into: [:]) { counts, line in
                for name in line.split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "_") }) {
                    counts[name, default: 0] += 1
                }
            }
        }
    }

    struct Fence {
        let before: String
        let after: String

        /// A lone word after the backticks names a language. A sentence there is the model talking on.
        var opensBlock: Bool {
            let text = after.trimmingCharacters(in: .whitespaces)
            return before.allSatisfy(\.isWhitespace) && text.first?.isLetter == true
                && !text.contains(where: \.isWhitespace)
        }
    }

    private static let statement =
        #"^\$?[A-Za-z_]\w*\s*=\s*([@$]?\w+\s*\(|[\[{"]|(-?[\d.]+|\$?\w+)\s*$)"#
    private static let continuation = #"^["\[\](){}]|^\w+\s*\(|[,(\[{)\]}"]$|^[-\d.,\s]+$"#

    static func separate(_ body: [String], in context: Context) -> (code: [String], prose: [String]) {
        var code: [String] = []
        var prose: [String] = []
        var scan = BracketScan()
        // The last line may be half a statement, so it waits for the rest.
        let waiting = context.isArriving ? body.count - 1 : body.count
        for (index, line) in body.enumerated() {
            // Without a closing fence, everything after the first sentence is prose.
            let isAfterProse = !context.isClosed && !prose.isEmpty
            if !isAfterProse, index == waiting || isCode(line, depth: scan.depth, in: context) {
                code.append(line)
                scan.read(line)
            } else {
                prose.append(line)
            }
        }
        return (code, prose)
    }

    /// Finds a run of three or more backticks outside a string. Reads the line once, however long it is.
    static func fence(in line: String) -> Fence? {
        let bytes = line.utf8
        let tick = UInt8(ascii: "`")
        let lastQuote = bytes.lastIndex(of: UInt8(ascii: "\""))
        var scan = BracketScan()
        var index = bytes.startIndex
        while index < bytes.endIndex {
            let runEnd = bytes[index...].firstIndex { $0 != tick } ?? bytes.endIndex
            guard runEnd > index else {
                scan.read(bytes[index])
                index = bytes.index(after: index)
                continue
            }
            // A quote that never ends on this line is damage, not a string that holds the fence.
            let isQuoted = scan.isInString && lastQuote.map { $0 >= runEnd } == true
            if !isQuoted, bytes.distance(from: index, to: runEnd) >= 3 {
                return Fence(before: String(line[..<index]), after: String(line[runEnd...]))
            }
            bytes[index ..< runEnd].forEach { scan.read($0) }
            index = runEnd
        }
        return nil
    }

    private static func isCode(_ line: String, depth: Int, in context: Context) -> Bool {
        let text = line.trimmingCharacters(in: .whitespaces)
        if isSentence(text) || isUnusedValue(text, in: context) {
            return false
        }
        if text.isEmpty || text.hasPrefix("//") || matches(text, statement) {
            return true
        }
        guard depth > 0 else { return false }
        // Inside brackets that do close, every line is code. Otherwise judge the line by its shape.
        return context.isBalanced || matches(text, continuation)
            || (context.isArriving && matches(text, #"^\$?\w+$"#))
    }

    /// Source never has two words side by side outside a string. A component call that forgot its quotes
    /// does, but it stays source, so nobody sees raw code.
    static func isSentence(_ line: String) -> Bool {
        let text = line.trimmingCharacters(in: .whitespaces)
        guard !text.hasPrefix("//"), !matches(text, #"^(\$?\w+\s*=\s*)?[@$]?\w+\("#) else { return false }
        let bare = text
            .replacingOccurrences(
                of: #""[^"\\]*+(?:\\.[^"\\]*+)*+("|$)"#,
                with: "\"\"",
                options: .regularExpression
            )
            .replacingOccurrences(of: "//.*", with: "", options: .regularExpression)
        return matches(bare, #"[\p{L}\d]\s+\p{L}"#)
    }

    /// `Target = 150` could be a value or a remark. If nothing in the finished block uses the name, it is
    /// a remark.
    private static func isUnusedValue(_ text: String, in context: Context) -> Bool {
        guard !context.isArriving, matches(text, #"^\w+\s*=\s*(-?[\d.]+|\w+)$"#) else { return false }
        let name = text.prefix { $0.isLetter || $0.isNumber || $0 == "_" }
        return name != "root" && context.nameCounts[name] == 1
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
