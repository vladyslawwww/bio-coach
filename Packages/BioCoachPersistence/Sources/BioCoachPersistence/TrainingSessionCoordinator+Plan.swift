public import BioCoachDomain
import Foundation
import OSLog

public extension TrainingSessionCoordinator {
    func selectRecommendation(_ recommendation: TrainingRecommendation) async {
        guard !state.isSaving, !state.isLoading, state.pendingConcern == nil else {
            return
        }
        state.recommendation = recommendation
        state.concernDecision = nil
        state.concernDecisionDate = nil
        state.isOverriding = false
        state.isSuggestionKept = false
        syncOverrideDefaults()
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }

    func beginOverride() {
        guard
            !state.isSaving,
            !state.isLoading,
            state.pendingConcern == nil,
            state.concernDecision != .pause,
            state.concernDecision != .skip,
            let recommendation = state.recommendation
        else {
            return
        }
        state.overrideDraft = TrainingOverrideDraft(
            loadKg: recommendation.target.loadKg ?? state.draft.loadKg,
            reps: recommendation.target.reps,
            sets: recommendation.target.sets
        )
        state.isOverriding = true
    }

    func applyOverride() async {
        guard
            !state.isSaving,
            !state.isLoading,
            state.pendingConcern == nil,
            state.concernDecision != .pause,
            state.concernDecision != .skip,
            let recommendation = state.recommendation
        else {
            return
        }
        state.recommendation = recommendation.overridden(
            loadKg: state.overrideDraft.loadKg,
            reps: state.overrideDraft.reps,
            sets: state.overrideDraft.sets
        )
        state.isOverriding = false
        state.isSuggestionKept = false
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }

    func cancelOverride() {
        guard !state.isSaving, !state.isLoading else {
            return
        }
        state.isOverriding = false
        syncOverrideDefaults()
    }

    func keepSuggestion() async {
        guard
            !state.isSaving,
            !state.isLoading,
            state.pendingConcern == nil,
            state.concernDecision != .pause,
            state.concernDecision != .skip,
            state.recommendation != nil
        else {
            return
        }
        state.isOverriding = false
        state.isSuggestionKept = true
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }
}

extension TrainingSessionCoordinator {}

extension TrainingSessionCoordinator {
    @discardableResult
    func persistCurrentPlan(lastSessionID: UUID?) async -> Bool {
        let snapshot = TrainingPlanSnapshot(
            lastSessionID: lastSessionID,
            historyRevision: TrainingHistoryRevision.make(for: state.history),
            feedback: state.feedback,
            recommendation: state.recommendation,
            isSuggestionKept: state.isSuggestionKept,
            monthlyFee: state.monthlyFee,
            venuePreferences: state.venuePreferences,
            pendingConcern: state.pendingConcern,
            concernDecision: state.concernDecision,
            concernDecisionDate: state.concernDecisionDate
        )
        do {
            try await planRepository.save(snapshot)
            return true
        } catch {
            logger.error("Training plan save failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    func syncOverrideDefaults() {
        state.overrideDraft = TrainingOverrideDraft(
            loadKg: state.recommendation?.target.loadKg ?? state.draft.loadKg,
            reps: state.recommendation?.target.reps ?? state.draft.reps,
            sets: state.recommendation?.target.sets ?? TrainingProgressionEngine.workingSetCount
        )
    }
}
