public import BioCoachDomain
import Foundation

public extension TrainingSessionCoordinator {
    func reportConcern(_ concern: TrainingConcern) async {
        guard !state.isSaving, !state.isLoading else { return }
        state.pendingConcern = concern
        state.concernDecision = nil
        state.concernDecisionDate = nil
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }

    func resolveConcern(_ decision: TrainingConcernDecision) async {
        guard !state.isSaving, !state.isLoading, state.pendingConcern != nil else { return }
        state.pendingConcern = nil
        state.concernDecision = decision
        state.concernDecisionDate = now()
        if decision == .skip || decision == .alternative {
            state.recommendation = nil
            state.isSuggestionKept = false
            syncOverrideDefaults()
        }
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }

    func resumePausedPlan() async {
        guard !state.isSaving, !state.isLoading, state.concernDecision == .pause else { return }
        state.concernDecision = nil
        state.concernDecisionDate = nil
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }

    func restoreReportedConcernIfCurrent(_ saved: TrainingPlanSnapshot?) -> Bool {
        guard
            let saved,
            shouldRestoreConcernPlan(saved),
            saved.pendingConcern != nil
            || saved.lastSessionID == state.history.last?.id
            && (saved.historyRevision == nil
                || saved.historyRevision == TrainingHistoryRevision.make(for: state.history))
        else {
            return false
        }
        applySavedPlan(saved, recommendation: saved.recommendation)
        return true
    }

    private func shouldRestoreConcernPlan(_ saved: TrainingPlanSnapshot) -> Bool {
        guard let decision = saved.concernDecision else {
            return saved.pendingConcern != nil
        }
        guard decision == .skip else { return true }
        guard let decisionDate = saved.concernDecisionDate else { return false }
        return Calendar.current.isDate(decisionDate, inSameDayAs: now())
    }
}
