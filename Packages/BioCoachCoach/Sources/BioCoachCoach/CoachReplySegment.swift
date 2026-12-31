import Foundation

/// One piece of a Coach reply: words, or a block of OpenUI source the app draws as native components.
public enum CoachReplySegment: Equatable, Sendable {
    case prose(String)
    case component(source: String, isComplete: Bool)

    private struct Block {
        let source: String
        let isComplete: Bool
        /// Index of the first line after the block.
        let next: Int
    }

    private static let fence = "```"
    private static let openingFences: Set<String> = ["```openui", "```openui-lang"]

    /// Splits a reply into prose and component blocks, in reading order.
    ///
    /// Prose always survives. When a block never closes, text after a blank line that is not an OpenUI
    /// statement counts as prose.
    /// - Parameter isStreaming: Holds back a last line that may still become an opening fence.
    public static func split(_ reply: String, isStreaming: Bool = false) -> [Self] {
        var lines = reply.components(separatedBy: "\n")
        if isStreaming, let last = lines.last, isPartialOpening(last) {
            lines.removeLast()
        }
        var segments: [Self] = []
        var prose: [String] = []
        var index = 0
        while index < lines.count {
            guard isOpening(lines[index]) else {
                prose.append(lines[index])
                index += 1
                continue
            }
            segments.appendProse(prose)
            prose = []
            let block = readBlock(lines[(index + 1)...], isStreaming: isStreaming)
            segments.append(.component(source: block.source, isComplete: block.isComplete))
            index = block.next
        }
        segments.appendProse(prose)
        return segments
    }

    private static func readBlock(
        _ lines: ArraySlice<String>,
        isStreaming: Bool
    ) -> Block {
        let boundary = lines.firstIndex { isClosing($0) || isOpening($0) } ?? lines.endIndex
        let body = lines[..<boundary]
        if boundary < lines.endIndex, isClosing(lines[boundary]) {
            return Block(source: body.joined(separator: "\n"), isComplete: true, next: boundary + 1)
        }
        let end = body.indices.first { index in
            index > body.startIndex && isBlank(body[index - 1])
                && !isBlank(body[index]) && !isStatement(
                    body[index],
                    mayGrow: isStreaming && index == body.endIndex - 1
                )
        } ?? boundary
        return Block(source: body[..<end].joined(separator: "\n"), isComplete: false, next: end)
    }

    private static func isOpening(_ line: String) -> Bool {
        openingFences.contains(line.trimmingCharacters(in: .whitespaces).lowercased())
    }

    private static func isPartialOpening(_ line: String) -> Bool {
        let text = line.trimmingCharacters(in: .whitespaces).lowercased()
        return !text.isEmpty && openingFences.contains { $0.hasPrefix(text) && $0 != text }
            && !openingFences.contains(text)
    }

    private static func isClosing(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces) == fence
    }

    private static func isBlank(_ line: String) -> Bool {
        line.allSatisfy(\.isWhitespace)
    }

    /// - Parameter mayGrow: The line is still arriving, so a lone name may yet become a statement.
    private static func isStatement(_ line: String, mayGrow: Bool) -> Bool {
        let pattern = mayGrow ? #"^\s*[$A-Za-z_]\w*\s*(=|$)"# : #"^\s*[$A-Za-z_]\w*\s*="#
        return line.range(of: pattern, options: .regularExpression) != nil
    }
}

private extension [CoachReplySegment] {
    mutating func appendProse(_ lines: [String]) {
        let text = lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
        guard !text.allSatisfy(\.isWhitespace) else { return }
        append(.prose(text))
    }
}
