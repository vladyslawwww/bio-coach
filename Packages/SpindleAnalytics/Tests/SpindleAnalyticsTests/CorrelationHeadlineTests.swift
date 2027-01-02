import SpindleAnalytics
import SpindleDomain
import Testing

@Suite("What a pattern says to its reader")
struct CorrelationHeadlineTests {
    @Test("Each finding is one plain sentence that follows its direction", arguments: [
        ("late-bedtime-gym-skip", 0.3, "After late nights you train less often."),
        ("late-bedtime-rir", 1.2, "After late nights you stop your sets earlier."),
        ("late-bedtime-rir", -1.2, "After late nights you push your sets further."),
        ("protein-strength", 0.1, "You lift more after days with enough protein."),
        ("protein-strength", -0.1, "You lift less after days with enough protein."),
        ("low-mood-training", 0.4, "After a low mood you train less often."),
        ("low-mood-training", -0.4, "After a low mood you train more often."),
        ("high-stress-training", 0.4, "After a stressful day you train less often."),
        ("high-stress-training", -0.4, "After a stressful day you train more often."),
        ("something-new", 0.4, "Trigger."),
    ])
    func headline(id: String, delta: Double, words: String) {
        let finding = CorrelationFinding(
            id: id,
            triggerSummary: "Trigger",
            outcomeSummary: "Outcome",
            effectDelta: delta,
            sampleSize: 8,
            actionableNudge: ""
        )
        #expect(finding.headline == words)
    }
}
