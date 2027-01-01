public import SpindleDomain

public extension TrainingSessionCoordinator {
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

public extension TrainingSessionCoordinator {
    @discardableResult
    func updateMonthlyFee(_ fee: Double) async -> Bool {
        guard !state.isSaving, !state.isLoading, fee.isFinite else { return false }
        let previous = state.monthlyFee
        state.monthlyFee = max(0, fee)
        guard await persistCurrentPlan(lastSessionID: state.history.last?.id) else {
            state.monthlyFee = previous
            return false
        }
        return true
    }

    @discardableResult
    func updateVenuePreferences(_ preferences: TrainingVenuePreferences) async -> Bool {
        guard !state.isSaving, !state.isLoading else { return false }
        state.isSaving = true
        defer { state.isSaving = false }
        let previousPreferences = state.venuePreferences
        let previousMonthlyFee = state.monthlyFee
        state.venuePreferences = preferences
        if
            let membership = preferences.memberships
                .first(where: { $0.id == preferences.defaultMembershipID })
        {
            state.monthlyFee = membership.monthlyFee
        }
        guard await persistCurrentPlan(lastSessionID: state.history.last?.id) else {
            state.venuePreferences = previousPreferences
            state.monthlyFee = previousMonthlyFee
            return false
        }
        return true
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
