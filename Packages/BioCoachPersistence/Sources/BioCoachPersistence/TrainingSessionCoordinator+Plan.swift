public import BioCoachDomain
import Foundation
import OSLog

public extension TrainingSessionCoordinator {
    func selectRecommendation(_ recommendation: TrainingRecommendation) async {
        guard !state.isSaving, !state.isLoading else {
            return
        }
        state.recommendation = recommendation
        state.isOverriding = false
        state.isSuggestionKept = false
        syncOverrideDefaults()
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }

    func beginOverride() {
        guard !state.isSaving, !state.isLoading, let recommendation = state.recommendation else {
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
        guard !state.isSaving, !state.isLoading, let recommendation = state.recommendation else {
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
        guard !state.isSaving, !state.isLoading, state.recommendation != nil else {
            return
        }
        state.isOverriding = false
        state.isSuggestionKept = true
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }

    func updateMonthlyFee(_ fee: Double) async {
        guard !state.isSaving, !state.isLoading else {
            return
        }
        state.monthlyFee = fee.isFinite ? max(0, fee) : 0
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }
}

extension TrainingSessionCoordinator {
    func completeCommittedSession(_ session: WorkoutSession) async {
        let refreshed = await refreshHistoryAfterCommit(session)
        state.history = refreshed.history
        state.refreshNotice = refreshed.notice
        state.recommendation = TrainingProgressionEngine.recommend(
            history: refreshed.history,
            exerciseName: session.sets.first?.exerciseName,
            feedback: state.feedback,
            isMinimumViableSession: session.isMinimumViableSession
        )
        state.isSuggestionKept = false
        state.isOverriding = false
        syncOverrideDefaults()
        state.finishedSession = session
        state.draft.discard()
        state.validationMessage = nil
        suspendedPlan = nil
        await persistCurrentPlan(lastSessionID: session.id)
    }

    func restoreOrRefreshPlan() async {
        let saved = await loadSavedPlan()
        if let saved {
            state.monthlyFee = saved.monthlyFee
        }
        guard !state.draft.isActive, state.finishedSession == nil, state.recommendation == nil else {
            return
        }
        if
            let saved,
            let recommendation = saved.recommendation,
            saved.lastSessionID == state.history.last?.id
        {
            applySavedPlan(saved, recommendation: recommendation)
            return
        }
        guard let lastSet = state.history.last?.sets.last else {
            return
        }
        state.recommendation = TrainingProgressionEngine.recommend(
            history: state.history,
            exerciseName: lastSet.exerciseName,
            feedback: state.feedback
        )
        syncOverrideDefaults()
    }

    func restoreSuspendedPlanIfPresent() {
        guard let suspendedPlan, let recommendation = suspendedPlan.recommendation else {
            state.isSuggestionKept = false
            return
        }
        applySavedPlan(suspendedPlan, recommendation: recommendation)
        self.suspendedPlan = nil
    }

    private func refreshHistoryAfterCommit(
        _ session: WorkoutSession
    ) async -> (history: [WorkoutSession], notice: String?) {
        do {
            return try await (repository.fetchAll(), nil)
        } catch {
            logger.error(
                "Training history refresh failed after save: \(error.localizedDescription, privacy: .public)"
            )
            var merged = state.history.filter { $0.id != session.id }
            merged.append(session)
            merged.sort(by: WorkoutSession.chronologicalOrder)
            return (merged, "Session saved, but history could not refresh.")
        }
    }

    private func loadSavedPlan() async -> TrainingPlanSnapshot? {
        do {
            return try await planRepository.load()
        } catch {
            logger.error("Training plan load failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func persistCurrentPlan(lastSessionID: UUID?) async {
        let snapshot = TrainingPlanSnapshot(
            lastSessionID: lastSessionID,
            feedback: state.feedback,
            recommendation: state.recommendation,
            isSuggestionKept: state.isSuggestionKept,
            monthlyFee: state.monthlyFee
        )
        do {
            try await planRepository.save(snapshot)
        } catch {
            logger.error("Training plan save failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func applySavedPlan(
        _ plan: TrainingPlanSnapshot,
        recommendation: TrainingRecommendation
    ) {
        state.soreness = plan.feedback.soreness
        state.energy = plan.feedback.energy
        state.recommendation = recommendation
        state.isSuggestionKept = plan.isSuggestionKept
        syncOverrideDefaults()
    }

    private func syncOverrideDefaults() {
        state.overrideDraft = TrainingOverrideDraft(
            loadKg: state.recommendation?.target.loadKg ?? state.draft.loadKg,
            reps: state.recommendation?.target.reps ?? state.draft.reps,
            sets: state.recommendation?.target.sets ?? TrainingProgressionEngine.workingSetCount
        )
    }
}
