import BioCoachDomain
import Foundation
import OSLog

public extension TrainingSessionCoordinator {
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
            await performHistoryAndPlanLoad()
        }
        loadTask = task
        await task.value
    }

    func retry() async {
        guard !state.isSaving, !state.isLoading else {
            return
        }
        hasLoadedHistory = false
        planLoadState = .unloaded
        state.mode = normalMode
        state.errorMessage = nil
        state.recommendation = nil
        state.isSuggestionKept = false
        state.refreshNotice = nil
        await loadHistory()
    }

    func startWorkoutWhenReady(
        isMinimumViableSession: Bool,
        isGymVisit: Bool = true
    ) async {
        guard state.mode != .error else {
            return
        }
        if !hasLoadedHistory || loadTask != nil {
            await loadHistory()
        }
        startWorkout(isMinimumViableSession: isMinimumViableSession, isGymVisit: isGymVisit)
    }
}

private struct PlanSnapshotReadError: Error {}

private extension TrainingSessionCoordinator {
    func performHistoryAndPlanLoad() async {
        do {
            let fetched = try await repository.fetchAll()
            guard !state.isSaving else {
                return
            }
            let savedPlan = try await readPlanSnapshot()
            guard !state.isSaving else {
                return
            }
            state.history = fetched
            state.refreshNotice = nil
            state.errorMessage = nil
            planLoadState = .loaded
            applyLoadedPlan(savedPlan)
            hasLoadedHistory = true
        } catch is PlanSnapshotReadError {
            hasLoadedHistory = false
            planLoadState = .failed
            state.mode = .error
            state.errorMessage =
                "Saved training plan could not load. Tap Retry to reload your target and gym fee."
        } catch {
            logger.error("Training history load failed: \(error.localizedDescription, privacy: .public)")
            hasLoadedHistory = false
            state.mode = .error
            state.errorMessage =
                "Training history could not load. Your logged sets stay on this device."
        }
    }

    func readPlanSnapshot() async throws -> TrainingPlanSnapshot? {
        do {
            return try await planRepository.load()
        } catch {
            logger.error("Training plan load failed: \(error.localizedDescription, privacy: .public)")
            throw PlanSnapshotReadError()
        }
    }

    func verifyPlanAbsentBeforeWrite() async -> Bool {
        guard state.mode != .error else {
            return false
        }
        do {
            let existing = try await planRepository.load()
            guard existing == nil else {
                logger.error("Refusing to overwrite an unloaded training plan snapshot.")
                planLoadState = .failed
                state.mode = .error
                state.errorMessage =
                    "Saved training plan was not loaded yet. Tap Retry before saving changes."
                return false
            }
            planLoadState = .loaded
            return true
        } catch {
            logger.error(
                "Training plan load failed before save: \(error.localizedDescription, privacy: .public)"
            )
            planLoadState = .failed
            state.mode = .error
            state.errorMessage =
                "Saved training plan could not load. Tap Retry to reload your target and gym fee."
            return false
        }
    }
}

extension TrainingSessionCoordinator {
    func canPersistPlan() async -> Bool {
        switch planLoadState {
        case .loaded:
            state.mode != .error
        case .failed:
            false
        case .unloaded:
            await verifyPlanAbsentBeforeWrite()
        }
    }

    func persistCurrentPlan(lastSessionID: UUID?) async {
        guard await canPersistPlan() else {
            return
        }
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
}
