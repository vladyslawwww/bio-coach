public import BioCoachDomain

public extension TrainingPlanRepositoryProtocol {
    func saveCoachingTrial(_ trial: CoachingTrial) async throws {
        let current = try await load()
        try await save(TrainingPlanSnapshot(
            lastSessionID: current?.lastSessionID,
            historyRevision: current?.historyRevision,
            feedback: current?.feedback ?? TrainingRecoveryFeedback(soreness: 3, energy: 3),
            recommendation: current?.recommendation,
            isSuggestionKept: current?.isSuggestionKept ?? false,
            monthlyFee: current?.monthlyFee ?? 0,
            venuePreferences: current?.venuePreferences,
            pendingConcern: current?.pendingConcern,
            concernDecision: current?.concernDecision,
            concernDecisionDate: current?.concernDecisionDate,
            coachingTrial: trial,
            goalConfiguration: current?.goalConfiguration,
            goalStrategyState: current?.goalStrategyState
        ))
    }
}

public extension InMemoryTrainingPlanRepository {
    func saveCoachingTrial(_ trial: CoachingTrial) async throws {
        snapshot = TrainingPlanSnapshot(
            lastSessionID: snapshot?.lastSessionID,
            historyRevision: snapshot?.historyRevision,
            feedback: snapshot?.feedback ?? TrainingRecoveryFeedback(soreness: 3, energy: 3),
            recommendation: snapshot?.recommendation,
            isSuggestionKept: snapshot?.isSuggestionKept ?? false,
            monthlyFee: snapshot?.monthlyFee ?? 0,
            venuePreferences: snapshot?.venuePreferences,
            pendingConcern: snapshot?.pendingConcern,
            concernDecision: snapshot?.concernDecision,
            concernDecisionDate: snapshot?.concernDecisionDate,
            coachingTrial: trial,
            goalConfiguration: snapshot?.goalConfiguration,
            goalStrategyState: snapshot?.goalStrategyState
        )
    }
}

public extension FileTrainingPlanRepository {
    func saveCoachingTrial(_ trial: CoachingTrial) throws {
        let current = try load()
        let updated = TrainingPlanSnapshot(
            lastSessionID: current?.lastSessionID,
            historyRevision: current?.historyRevision,
            feedback: current?.feedback ?? TrainingRecoveryFeedback(soreness: 3, energy: 3),
            recommendation: current?.recommendation,
            isSuggestionKept: current?.isSuggestionKept ?? false,
            monthlyFee: current?.monthlyFee ?? 0,
            venuePreferences: current?.venuePreferences,
            pendingConcern: current?.pendingConcern,
            concernDecision: current?.concernDecision,
            concernDecisionDate: current?.concernDecisionDate,
            coachingTrial: trial,
            goalConfiguration: current?.goalConfiguration,
            goalStrategyState: current?.goalStrategyState
        )
        try save(updated)
    }
}
