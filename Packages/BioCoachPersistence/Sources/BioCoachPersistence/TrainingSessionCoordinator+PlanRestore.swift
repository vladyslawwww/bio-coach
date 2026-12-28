import BioCoachDomain
import OSLog

extension TrainingSessionCoordinator {
    func restoreOrRefreshPlan() async {
        let saved = await loadSavedPlan()
        if let saved {
            state.monthlyFee = saved.monthlyFee
            state.venuePreferences = saved.venuePreferences ?? TrainingVenuePreferences()
        }
        if await routinePauseIsActive(now()) {
            routinePauseSuppressedRecommendation = true
            state.recommendation = nil
            state.isSuggestionKept = false
            syncOverrideDefaults()
            return
        }
        if restoreReportedConcernIfCurrent(saved) {
            return
        }
        guard !state.draft.isActive, state.finishedSession == nil, state.recommendation == nil else {
            return
        }
        if
            let saved,
            let recommendation = saved.recommendation,
            saved.lastSessionID == state.history.last?.id,
            saved.historyRevision == nil
            || saved.historyRevision == TrainingHistoryRevision.make(for: state.history)
        {
            applySavedPlan(saved, recommendation: recommendation)
            return
        }
        guard
            let exerciseName = saved?.recommendation?.exerciseName
            ?? state.history.last?.sets.last?.exerciseName
        else {
            return
        }
        let lastSet = state.history.last?.sets.last
        state.recommendation = TrainingProgressionEngine.recommend(
            history: state.history,
            exerciseName: exerciseName,
            exerciseID: lastSet?.exerciseID,
            venueID: lastSet?.venueID ?? state.history.last?.venueID,
            machineID: lastSet?.machineID,
            feedback: state.feedback
        )
        syncOverrideDefaults()
    }

    func restoreSuspendedPlanIfPresent() async {
        guard let suspendedPlan else {
            state.isSuggestionKept = false
            return
        }
        if await routinePauseIsActive(now()) {
            routinePauseSuppressedRecommendation = true
            state.recommendation = nil
            state.isSuggestionKept = false
            self.suspendedPlan = nil
            syncOverrideDefaults()
            return
        }
        if
            suspendedPlan.historyRevision == nil
            || suspendedPlan.historyRevision == TrainingHistoryRevision.make(for: state.history),
            let recommendation = suspendedPlan.recommendation
        {
            applySavedPlan(suspendedPlan, recommendation: recommendation)
        } else if
            let exerciseName = suspendedPlan.recommendation?.exerciseName
            ?? state.history.last?.sets.last?.exerciseName
        {
            state.recommendation = TrainingProgressionEngine.recommend(
                history: state.history,
                exerciseName: exerciseName,
                exerciseID: state.history.last?.sets.last?.exerciseID,
                venueID: state.history.last?.sets.last?.venueID ?? state.history.last?.venueID,
                machineID: state.history.last?.sets.last?.machineID,
                feedback: state.feedback
            )
            state.isSuggestionKept = false
            syncOverrideDefaults()
        }
        self.suspendedPlan = nil
    }

    func loadSavedPlan() async -> TrainingPlanSnapshot? {
        do {
            return try await planRepository.load()
        } catch {
            logger.error("Training plan load failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func applySavedPlan(
        _ plan: TrainingPlanSnapshot,
        recommendation: TrainingRecommendation?
    ) {
        state.soreness = plan.feedback.soreness
        state.energy = plan.feedback.energy
        state.recommendation = recommendation
        state.isSuggestionKept = plan.isSuggestionKept
        state.pendingConcern = plan.pendingConcern
        state.concernDecision = plan.concernDecision
        state.concernDecisionDate = plan.concernDecisionDate
        syncOverrideDefaults()
    }
}
