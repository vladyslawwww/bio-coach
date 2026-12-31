import Foundation

/// One piece of a Coach reply: words, or a block of OpenUI source the app draws as native components.
public enum CoachReplySegment: Equatable, Sendable {
    case prose(String)
    /// `isComplete` is false while the block is still arriving, and when it was cut off for good. Never
    /// draw an incomplete block: `[84.1, 8` would show a reading of 8.
    case component(source: String, isComplete: Bool)

    /// Splits a reply into prose and component blocks, in reading order.
    ///
    /// Models forget closing fences and write sentences inside blocks. Those sentences come back as prose
    /// after the block, so words are never lost with it.
    /// - Parameter isStreaming: Holds back a last line that may still become a fence or a statement.
    public static func split(_ reply: String, isStreaming: Bool = false) -> [Self] {
        var lines = reply
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")[...]
        if isStreaming, let last = lines.last, mayBecomeOpening(last) {
            lines.removeLast()
        }
        var segments: [Self] = []
        var prose: [String] = []
        while let line = lines.popFirst() {
            guard isOpening(line) else {
                prose.append(line)
                continue
            }
            segments.appendProse(prose)
            let block = CoachReplyBlock(reading: &lines, isStreaming: isStreaming)
            segments.append(.component(source: block.source, isComplete: block.isComplete))
            prose = block.strayProse
        }
        segments.appendProse(prose)
        return segments
    }

    static func isOpening(_ line: String) -> Bool {
        line
            .range(of: #"^\s*`{3,}\s*openui(-lang)?\s*$"#, options: [.regularExpression, .caseInsensitive]) !=
            nil
    }

    private static func mayBecomeOpening(_ line: String) -> Bool {
        let text = line.filter { !$0.isWhitespace }.lowercased()
        return !text.isEmpty && !isOpening(line) && "```openui-lang".hasPrefix(text)
    }
}

private extension [CoachReplySegment] {
    mutating func appendProse(_ lines: [String]) {
        let text = lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
        guard !text.allSatisfy(\.isWhitespace) else { return }
        append(.prose(text))
    }
}
