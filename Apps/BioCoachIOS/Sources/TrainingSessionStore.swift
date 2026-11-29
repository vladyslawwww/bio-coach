import BioCoachDomain
import BioCoachPersistence
import Foundation
import SwiftUI

/// Thin SwiftUI ObservableObject adapter over `TrainingSessionCoordinator`.
@MainActor
final class TrainingSessionStore: ObservableObject {
    private static let localRepository = FileWorkoutSessionRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/workouts.json")
    )
    private static let localPlanRepository = FileTrainingPlanRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/training-plan.json")
    )

    private let coordinator: TrainingSessionCoordinator
    private let liveActivity = RestTimerLiveActivity()

    init(
        scenario: AppLaunchScenario = .training,
        repository: (any WorkoutSessionRepositoryProtocol)? = nil,
        planRepository: (any TrainingPlanRepositoryProtocol)? = nil
    ) {
        let resolvedRepo: any WorkoutSessionRepositoryProtocol = if let repository {
            repository
        } else if scenario == .empty {
            Self.localRepository
        } else {
            InMemoryWorkoutSessionRepository()
        }
        let resolvedPlanRepo: any TrainingPlanRepositoryProtocol = if let planRepository {
            planRepository
        } else if scenario == .empty {
            Self.localPlanRepository
        } else {
            InMemoryTrainingPlanRepository()
        }
        let initialMode: TrainingScreenMode = switch scenario {
        case .trainingOffline:
            .offline
        case .trainingError:
            .error
        default:
            .live
        }
        coordinator = TrainingSessionCoordinator(
            mode: initialMode,
            repository: resolvedRepo,
            planRepository: resolvedPlanRepo
        )
        coordinator.onStateWillChange = { [weak self] in
            self?.objectWillChange.send()
        }
    }

    var state: TrainingSessionState {
        get { coordinator.state }
        set { coordinator.state = newValue }
    }

    var currencyCode: String {
        Locale.current.currency?.identifier ?? "USD"
    }

    var restTimerLiveActivityAvailable: Bool {
        liveActivity.isAvailable
    }

    var gymROI: GymMembershipROI {
        state.gymROI(now: Date(), currencyCode: currencyCode)
    }

    func loadHistory() async {
        await coordinator.loadHistory()
    }

    func retry() async {
        await coordinator.retry()
    }

    func startWorkout(isMinimumViableSession: Bool) {
        if coordinator.hasLoadedHistory, !coordinator.state.isLoading {
            coordinator.startWorkout(isMinimumViableSession: isMinimumViableSession)
        } else {
            Task { await coordinator.startWorkoutWhenReady(isMinimumViableSession: isMinimumViableSession) }
        }
    }

    func logSet() {
        coordinator.logSet()
    }

    func editSet(_ set: ExerciseSetLog) {
        coordinator.editSet(set)
    }

    func deleteSet(_ set: ExerciseSetLog) {
        coordinator.deleteSet(set)
    }

    func undoDelete() {
        coordinator.undoDelete()
    }

    func finishWorkout() async {
        await coordinator.finishWorkout()
        if !coordinator.state.draft.isActive {
            await liveActivity.end()
        }
    }

    func discardWorkout() {
        coordinator.discardWorkout()
        Task { await liveActivity.end() }
    }

    func beginOverride() {
        coordinator.beginOverride()
    }

    func applyOverride() async {
        await coordinator.applyOverride()
    }

    func cancelOverride() {
        coordinator.cancelOverride()
    }

    func keepSuggestion() async {
        await coordinator.keepSuggestion()
    }

    func updateMonthlyFee(_ fee: Double) async {
        await coordinator.updateMonthlyFee(fee)
    }

    func startRestTimer(durationSeconds: Int = 90) {
        coordinator.startRestTimer(durationSeconds: durationSeconds)
        if let deadline = coordinator.state.restTimer.deadline {
            liveActivity.start(deadline: deadline, exerciseName: coordinator.state.draft.exerciseName)
        }
    }

    func skipRestTimer() {
        coordinator.skipRestTimer()
        Task { await liveActivity.end() }
    }

    func restartRestTimer() {
        coordinator.restartRestTimer()
        if let deadline = coordinator.state.restTimer.deadline {
            Task { await liveActivity.restart(deadline: deadline) }
        }
    }
}
