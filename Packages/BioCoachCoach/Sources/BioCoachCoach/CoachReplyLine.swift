import Foundation

/// Tells OpenUI source from sentences, line by line.
enum CoachReplyLine {
    struct Context {
        /// Every bracket in the block closes.
        let isBalanced: Bool
        let isClosed: Bool
        /// More of the block may still stream in.
        let isArriving: Bool
    }

    struct Fence {
        let before: String
        let after: String
        let opensBlock: Bool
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

    /// Finds a run of three or more backticks outside a string.
    static func fence(in line: String) -> Fence? {
        var rest = line.startIndex ..< line.endIndex
        while let run = line.range(of: "`{3,}", options: .regularExpression, range: rest) {
            let before = String(line[..<run.lowerBound])
            let after = String(line[run.upperBound...])
            var scan = BracketScan()
            scan.read(before)
            // A quote that never ends on this line is damage, not a string that holds the fence.
            if !scan.isInString || !after.contains("\"") {
                let isAlone = before.allSatisfy(\.isWhitespace)
                return Fence(
                    before: before, after: after, opensBlock: isAlone && after.first?.isLetter == true
                )
            }
            rest = run.upperBound ..< line.endIndex
        }
        return nil
    }

    private static func isCode(_ line: String, depth: Int, in context: Context) -> Bool {
        let text = line.trimmingCharacters(in: .whitespaces)
        if text.isEmpty || text.hasPrefix("//") || matches(text, statement) {
            return true
        }
        guard depth > 0 else { return false }
        // Inside brackets that do close, every line is code. Otherwise judge the line by its shape.
        return context.isBalanced || matches(text, continuation)
            || (context.isArriving && matches(text, #"^\$?\w+$"#))
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
