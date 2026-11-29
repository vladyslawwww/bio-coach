import BioCoachDomain
import BioCoachPersistence
import Foundation
import SwiftUI

/// Thin SwiftUI ObservableObject adapter over `TrainingSessionCoordinator`.
@MainActor
final class TrainingSessionStore: ObservableObject {
    static let localRepository = FileWorkoutSessionRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/workouts.json")
    )
    private static let localPlanRepository = FileTrainingPlanRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/training-plan.json")
    )
    private static let localDraftRepository = FileTrainingDraftRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/active-training-draft.json")
    )

    private let coordinator: TrainingSessionCoordinator

    init(
        scenario: AppLaunchScenario = .training,
        repository: (any WorkoutSessionRepositoryProtocol)? = nil,
        planRepository: (any TrainingPlanRepositoryProtocol)? = nil,
        draftRepository: (any TrainingDraftRepositoryProtocol)? = nil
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
        let resolvedDraftRepo: any TrainingDraftRepositoryProtocol = if let draftRepository {
            draftRepository
        } else if scenario == .empty {
            Self.localDraftRepository
        } else {
            InMemoryTrainingDraftRepository()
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
            planRepository: resolvedPlanRepo,
            draftRepository: resolvedDraftRepo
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

    var gymROI: GymMembershipROI {
        state.gymROI(now: Date(), currencyCode: currencyCode)
    }

    func loadHistory(starterRecommendation: TrainingRecommendation? = nil) async {
        await coordinator.loadHistory()
        guard !coordinator.state.draft.isActive, let starterRecommendation else { return }
        var updated = coordinator.state
        updated.recommendation = starterRecommendation
        updated.isSuggestionKept = false
        coordinator.state = updated
    }

    func retry() async {
        await coordinator.retry()
    }

    func startRestTimer(duration: TimeInterval) {
        coordinator.startRestTimer(duration: duration)
    }

    func skipRestTimer() {
        coordinator.skipRestTimer()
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

    func editHistoricalSet(sessionID: UUID, set: ExerciseSetLog) async -> Bool {
        await coordinator.editHistoricalSet(sessionID: sessionID, set: set)
    }

    func deleteSet(_ set: ExerciseSetLog) {
        coordinator.deleteSet(set)
    }

    func undoDelete() {
        coordinator.undoDelete()
    }

    func finishWorkout() async {
        await coordinator.finishWorkout()
    }

    func shortenWorkout(remainingMinutes: Int, plannedExercises: [TrainingExercisePlan]) {
        coordinator.shortenWorkout(remainingMinutes: remainingMinutes, plannedExercises: plannedExercises)
    }

    func discardWorkout() {
        coordinator.discardWorkout()
    }

    func beginOverride() {
        coordinator.beginOverride()
    }

    func selectRecommendation(_ recommendation: TrainingRecommendation) {
        Task { await coordinator.selectRecommendation(recommendation) }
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
}
