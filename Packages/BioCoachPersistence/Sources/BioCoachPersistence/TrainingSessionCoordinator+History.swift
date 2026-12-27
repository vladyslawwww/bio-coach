public import BioCoachDomain
public import Foundation
import OSLog

public extension TrainingSessionCoordinator {
    /// Replaces one set in one completed session and refreshes only a matching future target.
    func editHistoricalSet(sessionID: UUID, set: ExerciseSetLog) async -> Bool {
        guard
            !state.isSaving, let original = state.history.first(where: { $0.id == sessionID }),
            original.sets.contains(where: { $0.id == set.id }) else { return false }
        let revised = revising(set, in: original)
        state.isSaving = true
        defer { state.isSaving = false }
        guard await saveHistoricalEdit(revised) else { return false }
        await refreshHistoryAfterEdit(revised, exerciseName: set.exerciseName)
        if state.finishedSession?.id == revised.id {
            state.finishedSession = revised
        }
        if let updatedRecommendation = refreshProgressAfterEdit(for: set.exerciseName) {
            let load = updatedRecommendation.target.loadKg.map { "\($0.formatted()) kg" } ?? "baseline load"
            state.refreshNotice = "Updated this session. \(set.exerciseName) is now \(load) × "
                + "\(updatedRecommendation.target.reps) for \(updatedRecommendation.target.sets) set(s)."
        } else {
            state.refreshNotice = "Updated this session. Your active workout and other targets were kept; "
                + "future suggestions for \(set.exerciseName) will use the corrected set."
        }
        if !state.draft.isActive {
            await persistCurrentPlan(lastSessionID: state.history.last?.id)
        }
        return true
    }

    private func revising(_ set: ExerciseSetLog, in original: WorkoutSession) -> WorkoutSession {
        let sets = original.sets.map { $0.id == set.id ? set : $0 }
        return WorkoutSession(
            id: original.id,
            startedAt: original.startedAt,
            durationMinutes: original.durationMinutes,
            sets: sets,
            isMinimumViableSession: original.isMinimumViableSession,
            isGymVisit: original.isGymVisit,
            isShortened: original.isShortened,
            source: original.source
        )
    }

    private func refreshProgressAfterEdit(for exerciseName: String) -> TrainingRecommendation? {
        guard
            state.pendingConcern == nil, state.concernDecision != .pause,
            state.concernDecision != .skip
        else {
            return nil
        }
        if
            !state.draft.isActive,
            state.recommendation?.exerciseName.caseInsensitiveCompare(exerciseName) == .orderedSame
        {
            state.recommendation = TrainingProgressionEngine.recommend(
                history: state.history,
                exerciseName: exerciseName,
                feedback: state.feedback
            )
            state.isSuggestionKept = false
            state.isOverriding = false
            syncOverrideDefaults()
            return state.recommendation
        }
        return nil
    }

    private func saveHistoricalEdit(_ session: WorkoutSession) async -> Bool {
        do {
            try await repository.upsert(session)
            return true
        } catch {
            logger.error("Training history edit failed: \(error.localizedDescription, privacy: .public)")
            state.refreshNotice = "This session could not be updated. Your saved history is unchanged."
            return false
        }
    }

    private func refreshHistoryAfterEdit(_ revised: WorkoutSession, exerciseName: String) async {
        state.history = replacing(revised, in: state.history)
        state.refreshNotice = "Updating future suggestions for \(exerciseName) from the corrected set."
        do {
            state.history = try await repository.fetchAll()
        } catch {
            logger
                .error(
                    "History refresh failed: \(error.localizedDescription, privacy: .public)"
                )
            state.refreshNotice = "Session updated. History refresh failed; "
                + "the corrected set remains visible."
        }
    }

    private func replacing(_ session: WorkoutSession, in history: [WorkoutSession]) -> [WorkoutSession] {
        var updated = history.filter { $0.id != session.id }
        updated.append(session)
        return updated.sorted(by: WorkoutSession.chronologicalOrder)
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
        state.finishedPlannedSession = state.draft.plannedSession
        state.finishedSession = session
        state.draft.discard()
        state.validationMessage = nil
        suspendedPlan = nil
        await persistCurrentPlan(lastSessionID: session.id)
    }

    func refreshHistoryAfterCommit(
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
}
