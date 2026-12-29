import BioCoachAnalytics
import BioCoachDomain
import Testing

@Suite("FAC-12 and FAC-41 plateau goal strategy")
struct PlateauGoalPlannerTests {
    @Test("AC-1 waits for enough strength observations")
    func waitsForTrendEvidence() {
        let review = review(values: [100, 100.5, 100.2], completed: 8, planned: 8, score: 62)

        #expect(review.proposal == nil)
        #expect(review.explanation.contains("3 of 6"))
    }

    @Test("AC-1 requires consistent adherence before calling a plateau")
    func requiresConsistentAdherence() {
        let review = review(
            values: [100, 100.2, 100.1, 100.4, 100.1, 100.3],
            completed: 5,
            planned: 8,
            score: 62
        )

        #expect(review.proposal == nil)
        #expect(review.explanation.contains("5 of 8"))
    }

    @Test("AC-1 does not label a progressing or materially declining trend as a plateau")
    func rejectsNonPlateauTrends() {
        let progressing = review(values: [100, 100, 101, 101, 102, 104], completed: 8, planned: 8, score: 70)
        let declining = review(values: [100, 96, 92, 88, 84, 80], completed: 8, planned: 8, score: 45)

        #expect(progressing.proposal == nil)
        #expect(declining.proposal == nil)
    }

    @Test("Plateau review includes the exact strength tolerance and minimum planned sessions")
    func includesTrendAtTolerance() {
        let boundary = review(values: [100, 101, 101, 102, 102, 103], completed: 6, planned: 6, score: 70)
        #expect(boundary.proposal != nil)
    }

    @Test("AC-1 proposes bounded milestones and approval rejects stale history")
    func proposesWithoutChangingActiveStrategyUntilCurrentApproval() {
        let review = review(
            values: [100, 100.2, 100.1, 0, 100.4, 100.1, 100.3],
            completed: 8,
            planned: 8,
            score: 62
        )
        let proposal = review.proposal

        #expect(proposal?.phase == .muscleGain)
        #expect(proposal?.target == 105)
        #expect(proposal?.milestones.map(\.month) == [1, 2, 3])
        #expect(proposal?.evidence.contains("Strength score 62/100") == true)
        #expect(proposal?.evidence.contains("6 measurements") == true)
        #expect(proposal?.uncertainty.isEmpty == false)

        let state = GoalStrategyState(
            activePhase: .maintenance,
            activeTarget: 100,
            pendingProposal: proposal
        )
        #expect(state.activePhase == .maintenance)
        #expect(state.activeTarget == 100)
        #expect(state.approving(proposalID: proposal?.id ?? "", currentRevision: "revision-2") == state)
        let approved = state.approving(proposalID: proposal?.id ?? "", currentRevision: "revision-1")
        #expect(approved.activePhase == .muscleGain)
        #expect(approved.activeTarget == 105)
        #expect(approved.pendingProposal == nil)
    }

    private var configuration: LongTermGoalConfiguration {
        LongTermGoalConfiguration(
            goalName: "Build sustainable strength",
            desiredPhase: .muscleGain,
            activePhase: .maintenance,
            activeTarget: 100,
            targetUnit: "kg",
            targetBounds: GoalTargetBounds(lower: 80, upper: 105),
            targetStep: 10
        )
    }

    private func review(values: [Double], completed: Int, planned: Int, score: Int) -> PlateauGoalReview {
        PlateauGoalPlanner.review(
            evidence: PlateauGoalEvidence(
                strengthValues: values,
                completedSessions: completed,
                plannedSessions: planned,
                currentStrengthScore: score,
                historyRevision: "revision-1"
            ),
            configuration: configuration
        )
    }
}
