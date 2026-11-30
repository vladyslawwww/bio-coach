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

    func updateDraftVenue(_ venueID: String?) {
        guard state.draft.isActive, !state.isSaving else { return }
        state.draft.venueID = venueID
        state.draft.isGymVisit = venueID != nil
        state.draft.confirmedEligibleMembershipIDs = []
        state.draft.machineID = nil
        state.draft.swapOriginMachineID = nil
        state.draft.swapOriginExerciseID = nil
    }

    func selectDraftMachine(_ machineID: String) {
        guard
            state.draft.isActive, !state.isSaving, let venueID = state.draft.venueID,
            let venue = state.venuePreferences.venues.first(where: { $0.id == venueID }),
            let machine = venue.machines?.first(where: { $0.id == machineID }) else { return }
        state.draft.exerciseName = machine.exerciseName
        state.draft.exerciseID = machine.exerciseID ?? TrainingExerciseIdentity.id(for: machine.exerciseName)
        state.draft.machineID = machine.id
        state.draft.swapOriginMachineID = machine.id
        state.draft.swapOriginExerciseID = state.draft.exerciseID
        applyMachineTarget(machine: machine, venueID: venueID)
    }

    func swapDraftMachine(to machineID: String) async {
        guard
            state.draft.isActive, !state.isSaving, let venueID = state.draft.venueID,
            let venueIndex = state.venuePreferences.venues.firstIndex(where: { $0.id == venueID })
        else { return }
        let venue = state.venuePreferences.venues[venueIndex]
        guard let replacement = venue.machines?.first(where: { $0.id == machineID }) else { return }
        let originID = state.draft.swapOriginMachineID ?? state.draft.machineID
        guard let originID else { return }
        let exerciseID = state.draft.swapOriginExerciseID
            ?? TrainingExerciseIdentity.id(for: state.draft.exerciseName)
        var swaps = venue.swapPreferences ?? []
        if let index = swaps.firstIndex(where: {
            $0.exerciseID == exerciseID && $0.originalMachineID == originID
        }) {
            if swaps[index].replacementMachineID == machineID {
                swaps[index].selectionCount += 1
            } else {
                swaps[index].replacementMachineID = machineID
                swaps[index].selectionCount = 1
                swaps[index].isDefault = false
            }
            if swaps[index].selectionCount >= 3, !swaps[index].isDefault {
                swaps[index].isDefault = true
                state.refreshNotice = "This swap is now the default here after three selections. "
                    + "You can undo it below."
            }
        } else {
            swaps.append(GymMachineSwapPreference(
                exerciseID: exerciseID,
                originalMachineID: originID,
                replacementMachineID: machineID,
                selectionCount: 1
            ))
        }
        var preferences = state.venuePreferences
        preferences.venues[venueIndex].swapPreferences = swaps
        state.venuePreferences = preferences
        state.draft.exerciseName = replacement.exerciseName
        state.draft.exerciseID = replacement.exerciseID
            ?? TrainingExerciseIdentity.id(for: replacement.exerciseName)
        state.draft.machineID = replacement.id
        state.draft.swapOriginMachineID = originID
        applyMachineTarget(machine: replacement, venueID: venueID)
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }

    func undoMachineSwapDefault(
        venueID: String,
        exerciseID: String,
        originalMachineID: String
    ) async {
        guard
            !state.isSaving,
            let venueIndex = state.venuePreferences.venues.firstIndex(where: { $0.id == venueID })
        else { return }
        var swaps = state.venuePreferences.venues[venueIndex].swapPreferences ?? []
        guard let index = swaps.firstIndex(where: {
            $0.exerciseID == exerciseID && $0.originalMachineID == originalMachineID && $0.isDefault
        }) else { return }
        swaps[index].isDefault = false
        var preferences = state.venuePreferences
        preferences.venues[venueIndex].swapPreferences = swaps
        state.venuePreferences = preferences
        state.refreshNotice = "The learned machine default was undone."
        await persistCurrentPlan(lastSessionID: state.history.last?.id)
    }

    func setDraftMembershipEligibility(_ membershipID: String, confirmed: Bool) {
        guard state.draft.isActive, !state.isSaving else { return }
        if confirmed {
            if !state.draft.confirmedEligibleMembershipIDs.contains(membershipID) {
                state.draft.confirmedEligibleMembershipIDs.append(membershipID)
            }
        } else {
            state.draft.confirmedEligibleMembershipIDs.removeAll { $0 == membershipID }
        }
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
            venuePreferences: state.venuePreferences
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

    func syncOverrideDefaults() {
        state.overrideDraft = TrainingOverrideDraft(
            loadKg: state.recommendation?.target.loadKg ?? state.draft.loadKg,
            reps: state.recommendation?.target.reps ?? state.draft.reps,
            sets: state.recommendation?.target.sets ?? TrainingProgressionEngine.workingSetCount
        )
    }
}
