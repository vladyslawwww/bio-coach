import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence

extension CoachingTrialController {
    func saveGoalConfiguration(_ configuration: LongTermGoalConfiguration) async {
        let state = GoalStrategyState(
            activePhase: configuration.activePhase,
            activeTarget: configuration.activeTarget
        )
        await saveGoal(configuration: configuration, state: state)
    }

    func proposeGoalReview(evidence: PlateauGoalEvidence) async -> PlateauGoalReview? {
        guard let configuration = goalConfiguration else { return nil }
        let currentState = goalStrategyState ?? GoalStrategyState(
            activePhase: configuration.activePhase,
            activeTarget: configuration.activeTarget
        )
        let effectiveConfiguration = LongTermGoalConfiguration(
            goalName: configuration.goalName,
            desiredPhase: configuration.desiredPhase,
            activePhase: currentState.activePhase,
            activeTarget: currentState.activeTarget,
            targetUnit: configuration.targetUnit,
            targetBounds: configuration.targetBounds,
            targetStep: configuration.targetStep
        )
        let review = PlateauGoalPlanner.review(
            evidence: evidence,
            configuration: effectiveConfiguration
        )
        let updatedState = GoalStrategyState(
            activePhase: currentState.activePhase,
            activeTarget: currentState.activeTarget,
            pendingProposal: review.proposal
        )
        await saveGoal(configuration: configuration, state: updatedState)
        return review
    }

    func approveGoalProposal(proposalID: String, currentRevision: String) async {
        guard let state = goalStrategyState else { return }
        let approved = state.approving(proposalID: proposalID, currentRevision: currentRevision)
        guard approved != state else {
            message = "This proposal is out of date. Review the current evidence before approving."
            return
        }
        guard let configuration = goalConfiguration else { return }
        let updatedConfiguration = LongTermGoalConfiguration(
            goalName: configuration.goalName,
            desiredPhase: configuration.desiredPhase,
            activePhase: approved.activePhase,
            activeTarget: approved.activeTarget,
            targetUnit: configuration.targetUnit,
            targetBounds: configuration.targetBounds,
            targetStep: configuration.targetStep
        )
        await saveGoal(configuration: updatedConfiguration, state: approved)
    }

    func saveGoal(configuration: LongTermGoalConfiguration, state: GoalStrategyState) async {
        do {
            let current = try await repository.load()
            let snapshot = TrainingPlanSnapshot(
                lastSessionID: current?.lastSessionID,
                historyRevision: current?.historyRevision,
                feedback: current?.feedback ?? TrainingRecoveryFeedback(soreness: 3, energy: 3),
                recommendation: current?.recommendation,
                isSuggestionKept: current?.isSuggestionKept ?? false,
                monthlyFee: current?.monthlyFee ?? 0,
                venuePreferences: current?.venuePreferences,
                pendingConcern: current?.pendingConcern,
                concernDecision: current?.concernDecision,
                concernDecisionDate: current?.concernDecisionDate,
                coachingTrial: current?.coachingTrial,
                goalConfiguration: configuration,
                goalStrategyState: state
            )
            try await repository.save(snapshot)
            goalConfiguration = configuration
            goalStrategyState = state
            message = nil
        } catch {
            message = "Goal strategy could not be saved. Your active plan is unchanged."
        }
    }
}
