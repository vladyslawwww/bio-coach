public import BioCoachDomain
import Foundation
import OSLog

public extension TrainingSessionCoordinator {
    /// Uses the offline starter target only before any workout evidence or saved suggestion exists.
    func applyStarterRecommendationIfNeeded(_ recommendation: TrainingRecommendation) {
        guard
            !state.isSaving,
            !state.isLoading,
            !state.draft.isActive,
            state.history.isEmpty,
            state.recommendation == nil
        else {
            return
        }
        state.recommendation = recommendation
        state.isSuggestionKept = false
    }

    func loadHistory() async {
        if let existing = loadTask {
            await existing.value
            return
        }
        guard state.mode != .error, !state.isSaving else {
            return
        }
        state.isLoading = true
        let task = Task { @MainActor in
            defer {
                state.isLoading = false
                loadTask = nil
            }
            do {
                let fetched = try await repository.fetchAll()
                restoreActiveDraft()
                guard !state.isSaving else {
                    return
                }
                state.history = fetched
                state.refreshNotice = nil
                await restoreOrRefreshPlan()
                hasLoadedHistory = true
            } catch {
                logger.error("Training history load failed: \(error.localizedDescription, privacy: .public)")
                state.mode = .error
            }
        }
        loadTask = task
        await task.value
    }

    func retry() async {
        guard !state.isSaving, !state.isLoading else {
            return
        }
        hasLoadedHistory = false
        state.mode = .live
        state.recommendation = nil
        state.refreshNotice = nil
        await loadHistory()
    }

    func startWorkoutWhenReady(
        isMinimumViableSession: Bool,
        isGymVisit: Bool = true,
        venueID: String? = nil,
        recommendation: TrainingRecommendation? = nil
    ) async {
        if !hasLoadedHistory || loadTask != nil {
            await loadHistory()
        }
        startWorkout(
            isMinimumViableSession: isMinimumViableSession,
            isGymVisit: isGymVisit,
            venueID: venueID,
            recommendation: recommendation
        )
    }
}
