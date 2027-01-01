import Foundation
import OSLog

public extension TrainingSessionCoordinator {
    func loadHistory() async {
        if let existing = loadTask {
            await existing.value
            return
        }
        guard state.mode != .error else { return }
        state.isLoading = true
        let task = Task { @MainActor in
            defer {
                state.isLoading = false
                loadTask = nil
            }
            do {
                state.history = try await repository.fetchAll()
            } catch {
                logger.error("Training load failed: \(error.localizedDescription, privacy: .public)")
                state.mode = .error
            }
            await loadGyms()
        }
        loadTask = task
        await task.value
    }

    /// An unreadable gym file leaves workouts usable, and stays untouched because gyms can't be saved.
    private func loadGyms() async {
        do {
            state.gyms = try await gymRepository.load()
            gymsLoaded = true
        } catch {
            logger.error("Gym load failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
