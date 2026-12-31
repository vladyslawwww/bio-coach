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
            if let fence = CoachReplyLine.fence(in: line) {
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
        body = body.flatMap(CoachReplyRemark.split)
        let context = CoachReplyLine.Context(body: body, isClosed: isClosed, isArriving: isArriving)
        let (code, stray) = CoachReplyLine.separate(body, in: context)
        source = code.joined(separator: "\n").trimmingCharacters(in: .newlines)
        strayProse = stray + afterFence
        // Without a closing fence, `name = 15` may be the start of `name = 150`.
        let hasEnd = isClosed || source.last.map { ")]}".contains($0) } == true
        isComplete = hasEnd && !source.isEmpty && BracketScan
            .isBalanced(code) && !(isArriving && stray.isEmpty)
    }
}
