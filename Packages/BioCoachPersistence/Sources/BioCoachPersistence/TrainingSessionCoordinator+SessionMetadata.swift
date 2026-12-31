public import BioCoachDomain

public extension TrainingSessionCoordinator {
    func replaceSessionMetadata(expected: WorkoutSession, updated: WorkoutSession) async throws -> Bool {
        try await serializedDirectWrite {
            guard
                expected.id == updated.id,
                expected.source != .appleHealth,
                state.history.first(where: { $0.id == expected.id }) == expected
            else { return false }
            try await repository.upsert(updated)
            replaceInHistory(updated)
            return true
        }
    }
}
