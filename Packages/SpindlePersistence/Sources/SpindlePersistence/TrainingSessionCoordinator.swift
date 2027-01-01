public import Foundation
import OSLog
import SpindleDomain

/// Loads and changes saved workouts and gym settings.
@MainActor
public final class TrainingSessionCoordinator {
    public var state: TrainingSessionState {
        willSet { onStateWillChange?() }
    }

    public var onStateWillChange: (() -> Void)?

    let repository: any WorkoutSessionRepositoryProtocol
    let gymRepository: GymSettingsRepository
    let logger = Logger(subsystem: "io.github.vladyslawwww.spindle.persistence", category: "training")
    let makeID: @Sendable () -> UUID
    var loadTask: Task<Void, Never>?
    var gymsLoaded = false
    var directWriteActive = false
    var directWriteWaiters: [CheckedContinuation<Void, Never>] = []

    public init(
        mode: TrainingScreenMode = .live,
        repository: any WorkoutSessionRepositoryProtocol = InMemoryWorkoutSessionRepository(),
        gymRepository: GymSettingsRepository = GymSettingsRepository(file: nil),
        makeID: @escaping @Sendable () -> UUID = UUID.init
    ) {
        state = TrainingSessionState(mode: mode)
        self.repository = repository
        self.gymRepository = gymRepository
        self.makeID = makeID
    }
}
