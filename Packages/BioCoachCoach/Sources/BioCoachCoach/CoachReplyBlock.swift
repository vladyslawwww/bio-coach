import Foundation

/// Reads one component block, starting on the line after its opening fence.
struct CoachReplyBlock {
    let source: String
    let isComplete: Bool
    /// Sentences the model wrote inside the block, or right after its closing fence on the same line.
    let strayProse: [String]

    /// - Parameter lines: Loses the lines that belong to the block.
    init(reading lines: inout ArraySlice<String>, isStreaming: Bool) {
        var body: [String] = []
        var afterFence: [String] = []
        var isClosed = false
        while let line = lines.first {
            if let fence = Self.fence(in: line) {
                // A fence that names a language opens another block, so this one was never closed.
                guard !fence.opensBlock else { break }
                body.append(fence.before)
                afterFence = [fence.after]
                isClosed = true
                lines.removeFirst()
                break
            }
            body.append(line)
            lines.removeFirst()
        }
        let isArriving = isStreaming && !isClosed && lines.isEmpty
        let isBalanced = Self.isBalanced(body)
        var code: [String] = []
        var stray: [String] = []
        var scan = BracketScan()
        for (index, line) in body.enumerated() {
            let isLast = index == body.count - 1
            if isArriving, isLast || !stray.isEmpty {
                // Too early to tell, except that a line after prose is prose too.
                if stray.isEmpty {
                    code.append(line)
                } else {
                    stray.append(line)
                }
            } else if !isClosed, !stray.isEmpty {
                stray.append(line)
            } else if Self.isCode(line, depth: scan.depth, isBalanced: isBalanced, isArriving: isArriving) {
                code.append(line)
                scan.read(line)
            } else {
                stray.append(line)
            }
        }
        source = code.joined(separator: "\n").trimmingCharacters(in: .newlines)
        strayProse = stray + afterFence
        // Without a closing fence, `name = 15` may be the start of `name = 150`.
        let hasEnd = isClosed || source.last.map { ")]}".contains($0) } == true
        isComplete = hasEnd && !source.isEmpty && Self.isBalanced(code) && !(isArriving && stray.isEmpty)
    }

    private struct Fence {
        let before: String
        let after: String
        let opensBlock: Bool
    }

    /// Finds a run of three or more backticks outside a string.
    private static func fence(in line: String) -> Fence? {
        var searchStart = line.startIndex
        while let run = line.range(
            of: "`{3,}",
            options: .regularExpression,
            range: searchStart ..< line.endIndex
        ) {
            let before = String(line[..<run.lowerBound])
            let after = String(line[run.upperBound...])
            var scan = BracketScan()
            scan.read(before)
            // A quote that never ends on this line is damage, not a string that holds the fence.
            if !scan.isInString || !after.contains("\"") {
                let isAlone = before.allSatisfy(\.isWhitespace)
                let namesLanguage = after.first?.isLetter == true
                return Fence(before: before, after: after, opensBlock: isAlone && namesLanguage)
            }
            searchStart = run.upperBound
        }
        return nil
    }

    private static func isCode(
        _ line: String,
        depth: Int,
        isBalanced: Bool,
        isArriving: Bool
    ) -> Bool {
        let text = line.trimmingCharacters(in: .whitespaces)
        if text.isEmpty || text.hasPrefix("//") || matches(text, statement) {
            return true
        }
        guard depth > 0 else { return false }
        // Inside brackets that do close, every line is code. Otherwise judge the line by its shape.
        return isBalanced || matches(text, continuation) || (isArriving && matches(text, #"^\$?\w+$"#))
    }

    private static let statement =
        #"^\$?[A-Za-z_]\w*\s*=\s*([@$]?\w+\s*\(|[\[{"]|(-?[\d.]+|\$?\w+)\s*$)"#
    private static let continuation = #"^["\[\](){}]|^\w+\s*\(|[,(\[{)\]}"]$|^[-\d.,\s]+$"#

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func isBalanced(_ lines: [String]) -> Bool {
        var scan = BracketScan()
        lines.forEach { scan.read($0) }
        return scan.depth == 0 && !scan.isDamaged
    }
}

/// Counts open brackets outside strings.
private struct BracketScan {
    private(set) var depth = 0
    /// Whether the last line read ended inside a string.
    private(set) var isInString = false
    private(set) var isDamaged = false

    mutating func read(_ line: String) {
        isInString = false
        var isEscaped = false
        for character in line {
            if isEscaped {
                isEscaped = false
            } else if isInString, character == "\\" {
                isEscaped = true
            } else if character == "\"" {
                isInString.toggle()
            } else if !isInString, "([{".contains(character) {
                depth += 1
            } else if !isInString, ")]}".contains(character) {
                depth -= 1
            }
            isDamaged = isDamaged || depth < 0
        }
        isDamaged = isDamaged || isInString
    }
}
