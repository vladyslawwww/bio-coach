public import BioCoachDomain
public import Foundation

public extension TrainingSessionCoordinator {
    func startRestTimer(duration: TimeInterval) {
        state.restTimer = .started(duration: duration, at: now())
    }

    func skipRestTimer() {
        state.restTimer = nil
    }

    internal func restoreActiveDraft() {
        do {
            guard let snapshot = try draftRepository.load() else { return }
            sessionID = snapshot.sessionID
            startedAt = snapshot.startedAt
            state.draft = snapshot.draft
            state.restTimer = snapshot.restTimer
        } catch {
            logger.error("Training draft restore failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    internal func persistActiveDraft() {
        do {
            guard state.draft.isActive else {
                guard hasLoadedHistory else { return }
                try draftRepository.clear()
                return
            }
            try draftRepository.save(TrainingDraftSnapshot(
                draft: state.draft,
                restTimer: state.restTimer,
                sessionID: sessionID,
                startedAt: startedAt
            ))
        } catch {
            logger.error("Training draft persistence failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func logSet() {
        guard !state.isSaving else {
            return
        }
        do {
            try state.draft.logSet(newID: makeID())
            state.validationMessage = nil
        } catch {
            state.validationMessage = validationText(for: error)
        }
    }

    func shortenWorkout(
        remainingMinutes: Int,
        plannedExercises: [TrainingExercisePlan]
    ) {
        guard state.draft.isActive, !state.isSaving else { return }
        state.draft.shorten(remainingMinutes: remainingMinutes, plannedExercises: plannedExercises)
        state.validationMessage = nil
    }

    func editSet(_ set: ExerciseSetLog) {
        guard !state.isSaving else {
            return
        }
        state.draft.beginEditing(set)
    }

    func deleteSet(_ set: ExerciseSetLog) {
        guard !state.isSaving else {
            return
        }
        state.draft.deleteSet(id: set.id)
        state.validationMessage = nil
    }

    func undoDelete() {
        guard !state.isSaving else {
            return
        }
        state.draft.undoDelete()
    }

    func discardWorkout() async {
        guard !state.isSaving else {
            return
        }
        state.draft.discard()
        state.finishedPlannedSession = nil
        state.finishedSession = nil
        state.validationMessage = nil
        state.refreshNotice = nil
        state.isOverriding = false
        await restoreSuspendedPlanIfPresent()
    }

    func finishWorkout() async {
        guard state.draft.isActive, !state.draft.sets.isEmpty, !state.isSaving else {
            return
        }
        state.isSaving = true
        defer { state.isSaving = false }
        let session = WorkoutSession(
            id: sessionID,
            startedAt: startedAt,
            durationMinutes: max(1, Int(now().timeIntervalSince(startedAt) / 60)),
            sets: state.draft.sets,
            isMinimumViableSession: state.draft.isMinimumViableSession,
            isGymVisit: state.draft.isGymVisit,
            venueID: state.draft.venueID,
            confirmedEligibleMembershipIDs: state.draft.confirmedEligibleMembershipIDs,
            isShortened: state.draft.isShortened,
            source: .manualEntry
        )
        do {
            try await repository.upsert(session)
        } catch {
            logger.error("Training session save failed: \(error.localizedDescription, privacy: .public)")
            state.validationMessage = "Could not save the session. Your sets are still here."
            return
        }
        await completeCommittedSession(session)
    }

    internal func applyLearnedMachineDefault() {
        guard
            let venueID = state.draft.venueID,
            let venue = state.venuePreferences.venues.first(where: { $0.id == venueID }) else { return }
        let exerciseID = TrainingExerciseIdentity.id(for: state.draft.exerciseName)
        guard
            let preference = venue.swapPreferences?.first(where: {
                $0.exerciseID == exerciseID && $0.isDefault
            }),
            let machine = venue.machines?.first(where: { $0.id == preference.replacementMachineID })
        else { return }
        state.draft.exerciseName = machine.exerciseName
        state.draft.exerciseID = machine.exerciseID ?? exerciseID
        state.draft.machineID = machine.id
        state.draft.swapOriginMachineID = preference.originalMachineID
        state.draft.swapOriginExerciseID = exerciseID
        applyMachineTarget(machine: machine, venueID: venueID)
    }
}
