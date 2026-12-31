import BioCoachCoach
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
            .component(source: "root = Stack([a])\n\na = Replies([\"Yes\"])\n", isComplete: false),
            .prose("Sleep more.\nThen lift."),
        ])
    }

    @Test("A second opening fence ends an unclosed block")
    func reopenedBlock() {
        let reply = "```openui\nroot = Stack([])\n```openui\n\(Self.source)\n```"
        #expect(CoachReplySegment.split(reply) == [
            .component(source: "root = Stack([])", isComplete: false),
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
            .component(source: "root = Stack([])\n", isComplete: false), .prose("Done"),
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
        }
        let opened = CoachReplySegment.split("```openui", isStreaming: true)
        #expect(opened == [.component(source: "", isComplete: false)])
    }
}
