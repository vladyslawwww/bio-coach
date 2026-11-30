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

    func updateMonthlyFee(_ fee: Double) async {
        guard !state.isSaving, !state.isLoading else {
            return
        }
        state.monthlyFee = fee.isFinite ? max(0, fee) : 0
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }

    func updateVenuePreferences(_ preferences: TrainingVenuePreferences) async {
        guard !state.isSaving, !state.isLoading else { return }
        state.venuePreferences = preferences
        if
            let membership = preferences.memberships
                .first(where: { $0.id == preferences.defaultMembershipID })
        {
            state.monthlyFee = membership.monthlyFee
        }
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }
}

extension TrainingSessionCoordinator {
    func applyMachineTarget(machine: GymMachineProfile, venueID: String) {
        let recommendation = TrainingProgressionEngine.recommend(
            history: state.history,
            exerciseName: machine.exerciseName,
            exerciseID: machine.exerciseID,
            venueID: venueID,
            machineID: machine.id,
            feedback: state.feedback,
            isMinimumViableSession: state.draft.isMinimumViableSession
        )
        state.draft.activeTarget = recommendation.target
        state.draft.loadKg = recommendation.target.loadKg ?? 0
        state.draft.reps = recommendation.target.reps
    }
}

extension TrainingSessionCoordinator {
    func completeCommittedSession(_ session: WorkoutSession) async {
        let refreshed = await refreshHistoryAfterCommit(session)
        state.history = refreshed.history
        state.refreshNotice = refreshed.notice
        let lastSet = session.sets.first
        routinePauseSuppressedRecommendation = await routinePauseIsActive(now())
        state.recommendation = if routinePauseSuppressedRecommendation {
            nil
        } else {
            TrainingProgressionEngine.recommend(
                history: refreshed.history,
                exerciseName: lastSet?.exerciseName,
                exerciseID: lastSet?.exerciseID,
                venueID: lastSet?.venueID ?? session.venueID,
                machineID: lastSet?.machineID,
                feedback: state.feedback,
                isMinimumViableSession: session.isMinimumViableSession
            )
        }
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

    func persistCurrentPlan(lastSessionID: UUID?) async {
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
        } catch {
            logger.error("Training plan save failed: \(error.localizedDescription, privacy: .public)")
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

    func syncOverrideDefaults() {
        state.overrideDraft = TrainingOverrideDraft(
            loadKg: state.recommendation?.target.loadKg ?? state.draft.loadKg,
            reps: state.recommendation?.target.reps ?? state.draft.reps,
            sets: state.recommendation?.target.sets ?? TrainingProgressionEngine.workingSetCount
        )
    }
}
