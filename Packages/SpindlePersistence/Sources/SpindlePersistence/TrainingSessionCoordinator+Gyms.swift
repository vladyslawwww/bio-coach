import OSLog
public import SpindleDomain

public extension TrainingSessionCoordinator {
    /// Saves new gym settings. Returns false, keeping the old ones, until they were read from disk
    /// and while another change is being saved.
    @discardableResult
    func updateGyms(_ settings: GymSettings) async -> Bool {
        guard gymsLoaded, !state.isSaving, !state.isLoading else { return false }
        state.isSaving = true
        defer { state.isSaving = false }
        let previous = state.gyms
        state.gyms = settings
        do {
            try await gymRepository.save(settings)
            return true
        } catch {
            logger.error("Gym save failed: \(error.localizedDescription, privacy: .public)")
            state.gyms = previous
            return false
        }
    }
}
