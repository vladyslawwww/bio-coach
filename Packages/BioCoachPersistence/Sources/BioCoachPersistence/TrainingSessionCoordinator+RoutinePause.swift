import BioCoachDomain
import Foundation

public extension TrainingSessionCoordinator {
    func refreshRecommendationForCurrentEvidence() async {
        guard
            !state.draft.isActive,
            state.pendingConcern == nil,
            state.concernDecision != .pause,
            state.concernDecision != .skip
        else { return }
        guard await routinePauseIsActive(now()) == false else {
            routinePauseSuppressedRecommendation = true
            state.recommendation = nil
            state.isSuggestionKept = false
            syncOverrideDefaults()
            return
        }
        guard routinePauseSuppressedRecommendation else { return }
        routinePauseSuppressedRecommendation = false
        guard let lastSet = state.history.last?.sets.last else { return }
        state.recommendation = TrainingProgressionEngine.recommend(
            history: state.history,
            exerciseName: lastSet.exerciseName,
            exerciseID: lastSet.exerciseID,
            venueID: lastSet.venueID ?? state.history.last?.venueID,
            machineID: lastSet.machineID,
            feedback: state.feedback
        )
        state.isSuggestionKept = false
        state.isOverriding = false
        syncOverrideDefaults()
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }
}
