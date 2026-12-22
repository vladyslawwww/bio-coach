import BioCoachDomain
import BioCoachPersistence
import Testing

@Suite("Goal strategy persistence")
struct GoalStrategyPersistenceTests {
    @Test("AC-1: saving another plan field preserves configured and active goal state")
    func unrelatedPlanSavePreservesGoalStrategy() async throws {
        let proposal = GoalStrategyProposal(
            id: "history:maintenance:100",
            sourceRevision: "history",
            phase: .maintenance,
            target: 100,
            targetUnit: "kg",
            evidence: "Six stable measurements.",
            uncertainty: "Other factors may contribute.",
            milestones: [GoalStrategyMilestone(month: 1, description: "Review progress.")]
        )
        let configuration = LongTermGoalConfiguration(
            goalName: "Strength goal",
            desiredPhase: .maintenance,
            activePhase: .muscleGain,
            activeTarget: 95,
            targetUnit: "kg",
            targetBounds: GoalTargetBounds(lower: 80, upper: 100),
            targetStep: 5
        )
        let initial = TrainingPlanSnapshot(
            lastSessionID: nil,
            feedback: TrainingRecoveryFeedback(soreness: 3, energy: 3),
            recommendation: nil,
            goalConfiguration: configuration,
            goalStrategyState: GoalStrategyState(
                activePhase: .muscleGain,
                activeTarget: 95,
                pendingProposal: proposal
            )
        )
        let repository = InMemoryTrainingPlanRepository(initial: initial)
        try await repository.save(TrainingPlanSnapshot(
            lastSessionID: nil,
            feedback: TrainingRecoveryFeedback(soreness: 2, energy: 4),
            recommendation: nil
        ))

        let saved = try await repository.load()
        #expect(saved?.goalConfiguration == configuration)
        #expect(saved?.goalStrategyState?.activePhase == .muscleGain)
        #expect(saved?.goalStrategyState?.activeTarget == 95)
        #expect(saved?.goalStrategyState?.pendingProposal == proposal)
    }
}
