import BioCoachCoach
import BioCoachDomain
import Testing

@Suite("Offline daily coach")
struct OfflineDailyCoachTests {
    @Test("AC-1: Empty history suggests a check-in")
    func startsWithCheckIn() {
        #expect(OfflineDailyCoach().brief(scores: nil).oneNextAction == "Log how you feel today.")
    }

    @Test("AC-1: Low readiness takes priority over a training suggestion")
    func favorsReadiness() {
        let scores = CoachPillarScores(
            physique: 70,
            longevity: 80,
            strength: 0,
            consistency: 10,
            readiness: 30
        )
        let finding = CorrelationFinding(
            id: "sample",
            triggerSummary: "Later bedtime",
            outcomeSummary: "Fewer training days",
            effectDelta: 0.4,
            sampleSize: 10,
            actionableNudge: "Set out training clothes."
        )
        let brief = OfflineDailyCoach().brief(scores: scores, finding: finding)
        #expect(brief.oneNextAction == "Pick a 15-minute Minimum Viable Session for today.")
    }

    @Test("AC-1: A supported observation supplies a next action when readiness is adequate")
    func surfacesObservedPattern() {
        let scores = CoachPillarScores(
            physique: 70,
            longevity: 80,
            strength: 0,
            consistency: 10,
            readiness: 70
        )
        let finding = CorrelationFinding(
            id: "sample",
            triggerSummary: "Later bedtime",
            outcomeSummary: "Fewer training days",
            effectDelta: 0.4,
            sampleSize: 10,
            actionableNudge: "Set out training clothes."
        )
        let brief = OfflineDailyCoach().brief(scores: scores, finding: finding)
        #expect(brief.oneNextAction == "Set out training clothes.")
        #expect(brief.explanation.contains("10 day pairs"))
    }
}
