import BioCoachCoach
import Testing

@Suite("Coach reply lines")
struct CoachReplyLineTests {
    @Test("Words that resemble source come back as prose from a closed block", arguments: [
        "Target = 150",
        "Total = [see above] shows progress",
        "Protein = 150 g",
        "Don't rush, sleep first,",
    ])
    func remarksInClosedBlock(remark: String) {
        #expect(CoachReplySegment.split("```openui\nroot = Stack([])\n\(remark)\n```") == [
            .component(source: "root = Stack([])", isComplete: true), .prose(remark),
        ])
    }

    @Test("A sentence between brackets leaves the block intact")
    func sentenceBetweenBrackets() {
        let remark = "Here is your chart (weekly) :)"
        let reply = "```openui\nroot = Stack([\n\(remark)\na\n])\na = Replies([\"Yes\"])\n```"
        #expect(CoachReplySegment.split(reply) == [
            .component(source: "root = Stack([\na\n])\na = Replies([\"Yes\"])", isComplete: true),
            .prose(remark),
        ])
    }

    @Test("Source is never shown as prose", arguments: [
        "root = Stats([Stat(Sleep time, 7)])",
        "root = Stack([\n  Stat(\"Sleep time\", 7), // last night only\n  \"two words\", 5\n])",
        "// two words\nroot = Stack([])",
        "root = Text(\"```\")",
        "root = Text(\"He said \\\"go now\\\" twice\")",
    ])
    func sourceStaysSource(source: String) {
        #expect(CoachReplySegment.split("```openui\n\(source)\n```") == [
            .component(source: source, isComplete: true),
        ])
    }

    @Test("A sentence against a closing fence loses the backticks, a language name opens a new block")
    func textAfterFence() {
        #expect(CoachReplySegment.split("```openui\nroot = Stack([])\n```Done, see above.\nMore words") == [
            .component(source: "root = Stack([])", isComplete: true), .prose("Done, see above.\nMore words"),
        ])
        #expect(CoachReplySegment.split("```openui\nroot = Stack([])\n```json\n{}\n```") == [
            .component(source: "root = Stack([])", isComplete: true), .prose("```json\n{}\n```"),
        ])
    }

    @Test("An accent joined to a quote or bracket does not hide it")
    func combiningMarks() {
        let source = "root = Replies([\"\u{301}x\"])"
        #expect(CoachReplySegment.split("```openui\n\(source)\n```") == [
            .component(source: source, isComplete: true),
        ])
    }

    @Test("Long unusual lines are read once", .timeLimit(.minutes(1)), arguments: [
        "``` ", "a", " ", "\\\\", "a ", "(", "word ",
    ])
    func longLine(unit: String) {
        let source = "root = Text(\"" + String(repeating: unit, count: 100_000) + "\")"
        #expect(CoachReplySegment.split("```openui\n\(source)\n```") == [
            .component(source: source, isComplete: true),
        ])
        let bare = "root = Stack([])\nx" + String(repeating: unit, count: 100_000)
        #expect(!CoachReplySegment.split("```openui\n\(bare)").isEmpty)
    }
}
