import BioCoachAnalytics
import BioCoachDomain
import Testing

@Suite("Midweek pattern timing")
struct MidweekPatternReviewTests {
    @Test("AC-1: one supported timely pattern is raised and comparable observations wait")
    func raisesOnePatternAndDefersTheRest() {
        let urgent = finding(id: "sleep", effect: 0.35, count: 8)
        let comparable = finding(id: "mood", effect: 0.25, count: 7)

        let review = MidweekPatternReview(findings: [comparable, urgent], weekday: 4)

        #expect(review.timelyFinding == urgent)
        #expect(review.deferredFindings == [comparable])
    }

    @Test("AC-1: a small sample is deferred until the weekly review")
    func defersWeakEvidence() {
        let weak = finding(id: "sleep", effect: 0.35, count: 5)
        let review = MidweekPatternReview(findings: [weak], weekday: 4)

        #expect(review.timelyFinding == nil)
        #expect(review.deferredFindings == [weak])
    }

    @Test("Equal effect deltas break ties deterministically by ascending ID")
    func equalEffectDeltasTieBreakByAscendingID() {
        let beta = finding(id: "beta", effect: 0.30, count: 8)
        let alpha = finding(id: "alpha", effect: 0.30, count: 8)
        let review = MidweekPatternReview(findings: [beta, alpha], weekday: 4)
        #expect(review.timelyFinding?.id == "alpha")
    }

    private func finding(id: String, effect: Double, count: Int) -> CorrelationFinding {
        CorrelationFinding(
            id: id,
            triggerSummary: "Observed condition",
            outcomeSummary: "Outcome changed",
            effectDelta: effect,
            sampleSize: count,
            actionableNudge: "Try a small adjustment."
        )
    }
}
