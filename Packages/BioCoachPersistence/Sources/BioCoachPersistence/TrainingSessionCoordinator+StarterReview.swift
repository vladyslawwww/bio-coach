public import BioCoachDomain

public struct StarterWeekReview: Equatable, Sendable {
    public let recommendation: TrainingRecommendation
    let savedPlan: TrainingPlanSnapshot?
    let history: [WorkoutSession]
}

public extension TrainingSessionCoordinator {
    func reviewStarterWeek(_ starter: TrainingRecommendation) async throws -> StarterWeekReview? {
        guard !state.isSaving else { return nil }
        return try await makeStarterWeekReview(starter)
    }

    func keepStarterWeekReview(
        _ review: StarterWeekReview,
        starter: TrainingRecommendation
    ) async throws -> Bool {
        guard canReviewStarterWeek, !state.isSaving else { return false }
        state.isSaving = true
        defer { state.isSaving = false }
        guard try await makeStarterWeekReview(starter) == review else { return false }
        let saved = review.savedPlan
        let snapshot = TrainingPlanSnapshot(
            lastSessionID: review.history.last?.id,
            historyRevision: TrainingHistoryRevision.make(for: review.history),
            feedback: saved?.feedback ?? state.feedback,
            recommendation: review.recommendation,
            isSuggestionKept: true,
            monthlyFee: saved?.monthlyFee ?? state.monthlyFee,
            venuePreferences: saved?.venuePreferences ?? state.venuePreferences
        )
        try await planRepository.save(snapshot)
        state.history = review.history
        state.recommendation = review.recommendation
        state.isSuggestionKept = true
        syncOverrideDefaults()
        return true
    }

    private func makeStarterWeekReview(_ starter: TrainingRecommendation) async throws -> StarterWeekReview? {
        guard canReviewStarterWeek, await !routinePauseIsActive(now()) else { return nil }
        let saved = try await planRepository.load()
        let history = try await repository.fetchAll().sorted(by: WorkoutSession.chronologicalOrder)
        guard
            canReviewStarterWeek,
            try draftRepository.load() == nil,
            saved?.pendingConcern == nil,
            saved?.concernDecision == nil,
            let session = history
                .last(where: { $0.sets.contains(where: { $0.exerciseName == starter.exerciseName }) }),
            let set = session.sets.last(where: { $0.exerciseName == starter.exerciseName })
        else { return nil }
        let recommendation = TrainingProgressionEngine.recommend(
            history: history,
            exerciseName: starter.exerciseName,
            exerciseID: set.exerciseID,
            venueID: set.venueID ?? session.venueID,
            machineID: set.machineID,
            feedback: saved?.feedback ?? state.feedback
        )
        let current = saved?.isSuggestionKept == true ? saved?.recommendation ?? starter : starter
        guard
            current.exerciseName == recommendation.exerciseName,
            saved?.recommendation?.isOverridden != true,
            current.target != recommendation.target
        else { return nil }
        return StarterWeekReview(recommendation: recommendation, savedPlan: saved, history: history)
    }

    private var canReviewStarterWeek: Bool {
        state.mode != .error && !state.isLoading && !state.draft.isActive && !state.isOverriding
            && state.pendingConcern == nil && state.concernDecision == nil
    }
}
