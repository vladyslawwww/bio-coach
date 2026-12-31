import BioCoachCoach
import Foundation
import Testing

@Suite("Coach reply segments")
struct CoachReplySegmentTests {
    private static let source = "root = Stack([a])\na = Replies([\"Yes\"])"

    @Test("A reply without a block stays one piece of prose")
    func plainProse() {
        let reply = "Up 2 kg.\n\n- Keep going\n- Rest **well**"
        #expect(CoachReplySegment.split(reply) == [.prose(reply)])
        #expect(CoachReplySegment.split("").isEmpty)
        #expect(CoachReplySegment.split(" \n ").isEmpty)
    }

    @Test(
        "Prose and blocks keep their reading order",
        arguments: ["```openui", "```openui-lang", "  ```OpenUI "]
    )
    func proseAroundBlocks(opening: String) {
        let first = "\(opening)\n\(Self.source)\n```"
        let second = "\(opening)\nroot = Stack([])\n```"
        let reply = "Before\n\n\(first)\n\nBetween\n\(second)\nAfter"
        #expect(CoachReplySegment.split(reply) == [
            .prose("Before"),
            .component(source: Self.source, isComplete: true),
            .prose("Between"),
            .component(source: "root = Stack([])", isComplete: true),
            .prose("After"),
        ])
    }

    @Test("Other code blocks stay prose")
    func otherCodeBlocks() {
        let reply = "Try\n```json\n{}\n```\nDone"
        #expect(CoachReplySegment.split(reply) == [.prose(reply)])
        #expect(CoachReplySegment.split(reply, isStreaming: true) == [.prose(reply)])
    }

    @Test("A closed block may hold blank lines and unusual text")
    func closedBlockIsVerbatim() {
        let source = "root = Stack([\n\n\"a\"\n])"
        let expected: [CoachReplySegment] = [.component(source: source, isComplete: true), .prose("End")]
        #expect(CoachReplySegment.split("```openui\n\(source)\n```\nEnd") == expected)
    }

    @Test("An unfinished block is marked and never hides the prose around it")
    func unfinishedBlock() {
        let cut = "Hi\n```openui\nroot = Stack([a"
        #expect(CoachReplySegment.split(cut) == [
            .prose("Hi"), .component(source: "root = Stack([a", isComplete: false),
        ])
        let unclosed = "```openui\nroot = Stack([a])\n\na = Replies([\"Yes\"])\n\nSleep more.\nThen lift."
        #expect(CoachReplySegment.split(unclosed) == [
            .component(source: "root = Stack([a])\n\na = Replies([\"Yes\"])", isComplete: true),
            .prose("Sleep more.\nThen lift."),
        ])
    }

    @Test("A second opening fence ends an unclosed block")
    func reopenedBlock() {
        let reply = "```openui\nroot = Stack([])\n```openui\n\(Self.source)\n```"
        #expect(CoachReplySegment.split(reply) == [
            .component(source: "root = Stack([])", isComplete: true),
            .component(source: Self.source, isComplete: true),
        ])
    }

    @Test(
        "A fence that is still arriving is held back only while streaming",
        arguments: ["`", "```", "```open"]
    )
    func partialFence(tail: String) {
        let reply = "Look:\n\(tail)"
        #expect(CoachReplySegment.split(reply, isStreaming: true) == [.prose("Look:")])
        #expect(CoachReplySegment.split(reply) == [.prose(reply)])
    }

    @Test("A lone word after a blank line waits while streaming, then counts as prose")
    func ambiguousWord() {
        let reply = "```openui\nroot = Stack([])\n\nDone"
        let waiting: [CoachReplySegment] = [
            .component(source: "root = Stack([])\n\nDone", isComplete: false),
        ]
        #expect(CoachReplySegment.split(reply, isStreaming: true) == waiting)
        #expect(CoachReplySegment.split(reply) == [
            .component(source: "root = Stack([])", isComplete: true), .prose("Done"),
        ])
    }

    @Test("Every streamed prefix shows prose without raw block source")
    func streamedPrefixes() {
        let reply = "Up 2 kg.\n```openui\n\(Self.source)\n```\nKeep going."
        for end in reply.indices {
            let segments = CoachReplySegment.split(String(reply[..<end]), isStreaming: true)
            for case let .prose(text) in segments {
                #expect(!text.contains("`") && !text.contains("root"))
            }
            if reply[..<end].contains("kg.\n") {
                #expect(segments.first == .prose("Up 2 kg."))
            }
            for case let .component(source, isComplete: true) in segments {
                #expect(source == Self.source)
            }
        }
        let opened = CoachReplySegment.split("```openui", isStreaming: true)
        #expect(opened == [.component(source: "", isComplete: false)])
    }

    @Test("Sentences inside or against a block come back as prose", arguments: [
        "root = Stack([])\nSleep more tonight.",
        "root = Stack([])\nSleep more tonight.\n```",
        "root = Stack([])```\nSleep more tonight.",
        "root = Stack([])``` Sleep more tonight.",
        "root = Stack([])\n``` Sleep more tonight.",
        "root = Stack([])\n````\nSleep more tonight.",
        "// chart\nroot = Stack([\n\n])\n\nSleep more tonight.",
    ])
    func proseInsideBlock(body: String) {
        let segments = CoachReplySegment.split("```openui\n\(body)")
        #expect(segments.count == 2)
        #expect(segments.last == .prose("Sleep more tonight.") || segments
            .last == .prose(" Sleep more tonight."))
        guard case .component(let source, isComplete: true) = segments.first else {
            Issue.record("Expected a complete block, got \(segments)")
            return
        }
        #expect(source.contains("root = Stack([") && !source.contains("Sleep") && !source.contains("`"))
    }

    @Test("A sentence that looks like an assignment is still prose")
    func proseWithEqualsSign() {
        let target = "Protein = 150 g per day is your target."
        #expect(CoachReplySegment.split("```openui\nroot = Stack([])\n\n\(target)") == [
            .component(source: "root = Stack([])", isComplete: true), .prose(target),
        ])
        #expect(CoachReplySegment.split("```openui\nroot = Stack([name])\nname = 5\n```") == [
            .component(source: "root = Stack([name])\nname = 5", isComplete: true),
        ])
    }

    @Test("Windows line endings split like any others", arguments: ["\r\n", "\r"])
    func windowsLineEndings(ending: String) {
        let reply = "Hi\n```openui\n\(Self.source)\n```\nBye"
        let expected = CoachReplySegment.split(reply)
        #expect(expected.count == 3)
        #expect(CoachReplySegment.split(reply.replacingOccurrences(of: "\n", with: ending)) == expected)
        #expect(CoachReplySegment.split("Hi\n```openui\n\(Self.source)\n```\r\nBye") == expected)
    }

    @Test("A block cut off anywhere is never complete, so it cannot show a wrong number")
    func truncatedBlock() {
        let source = "root = TrendChart(\"Weight\", \"kg\", [\"2026-01-05\", \"2026-01-12\"], [84.1, 83.8])"
        for end in source.indices {
            let cut = String(source[..<end])
            // OpenUI itself reports a cut before the first bracket, because the component is unknown.
            let closed = cut.contains("(") ? ["```openui\n\(cut)\n```"] : []
            for reply in closed + ["```openui\n\(cut)"] {
                for segment in CoachReplySegment.split(reply) {
                    if case .component(_, isComplete: true) = segment {
                        Issue.record("Drew a block cut to: \(cut)")
                    }
                }
            }
        }
    }

    @Test("Prose after a block that was cut inside its brackets survives")
    func proseAfterCutBrackets() {
        let reply = "```openui\nroot = Stack([\n  Stats([Stat(\"Sleep\",\nSleep more tonight.\nThen lift."
        #expect(CoachReplySegment.split(reply) == [
            .component(source: "root = Stack([\n  Stats([Stat(\"Sleep\",", isComplete: false),
            .prose("Sleep more tonight.\nThen lift."),
        ])
    }

    @Test("Backticks and brackets inside strings belong to the component")
    func punctuationInStrings() {
        let source = #"root = Steps("Use ``` and ( and \\" here", [])"#.replacingOccurrences(
            of: #"\\"#,
            with: #"\"#
        )
        #expect(CoachReplySegment.split("```openui\n\(source)\n```") == [
            .component(source: source, isComplete: true),
        ])
    }
}
