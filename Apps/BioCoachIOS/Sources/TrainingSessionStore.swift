import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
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
    private static let localDeletionTombstones = FileWorkoutDeletionTombstoneRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/deleted-workouts.json")
    )

    let coordinator: TrainingSessionCoordinator
    private let deletionCoordinator: WorkoutHistoryDeletionCoordinator
    private let healthWorkoutDeleter: any HealthWorkoutDeletionSourceProtocol
    let demoVerifier: any ExerciseDemoVerificationProtocol
    @Published private(set) var pendingWorkoutDeletionIDs: Set<UUID> = []

    init(
        scenario: AppLaunchScenario = .training,
        repository: (any WorkoutSessionRepositoryProtocol)? = nil,
        planRepository: (any TrainingPlanRepositoryProtocol)? = nil,
        draftRepository: (any TrainingDraftRepositoryProtocol)? = nil,
        deletionTombstones: (any WorkoutDeletionTombstoneStoreProtocol)? = nil,
        healthWorkoutDeleter: (any HealthWorkoutDeletionSourceProtocol)? = nil,
        demoVerifier: any ExerciseDemoVerificationProtocol = FixtureExerciseDemoVerifier(evidence: [])
    ) {
        let resolvedRepo = Self.resolveWorkoutRepository(scenario: scenario, override: repository)
        let resolvedPlanRepo = Self.resolvePlanRepository(scenario: scenario, override: planRepository)
        let resolvedDraftRepo = Self.resolveDraftRepository(scenario: scenario, override: draftRepository)
        let resolvedTombstones = Self.resolveTombstoneStore(scenario: scenario, override: deletionTombstones)
        let resolvedHealthDeleter = Self.resolveHealthWorkoutDeleter(
            scenario: scenario,
            override: healthWorkoutDeleter
        )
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
        self.healthWorkoutDeleter = resolvedHealthDeleter
        self.demoVerifier = demoVerifier
        deletionCoordinator = WorkoutHistoryDeletionCoordinator(
            sessions: resolvedRepo,
            tombstones: resolvedTombstones
        )
        coordinator.onStateWillChange = { [weak self] in
            self?.objectWillChange.send()
        }
    }

    private static func resolveWorkoutRepository(
        scenario: AppLaunchScenario,
        override: (any WorkoutSessionRepositoryProtocol)?
    ) -> any WorkoutSessionRepositoryProtocol {
        if let override {
            return override
        }
        return scenario == .empty ? localRepository : InMemoryWorkoutSessionRepository()
    }

    private static func resolvePlanRepository(
        scenario: AppLaunchScenario,
        override: (any TrainingPlanRepositoryProtocol)?
    ) -> any TrainingPlanRepositoryProtocol {
        if let override {
            return override
        }
        return scenario == .empty ? localPlanRepository : InMemoryTrainingPlanRepository()
    }

    private static func resolveDraftRepository(
        scenario: AppLaunchScenario,
        override: (any TrainingDraftRepositoryProtocol)?
    ) -> any TrainingDraftRepositoryProtocol {
        if let override {
            return override
        }
        return scenario == .empty ? localDraftRepository : InMemoryTrainingDraftRepository()
    }

    private static func resolveTombstoneStore(
        scenario: AppLaunchScenario,
        override: (any WorkoutDeletionTombstoneStoreProtocol)?
    ) -> any WorkoutDeletionTombstoneStoreProtocol {
        if let override {
            return override
        }
        return scenario == .empty ? localDeletionTombstones : InMemoryWorkoutDeletionTombstoneStore()
    }

    private static func resolveHealthWorkoutDeleter(
        scenario: AppLaunchScenario,
        override: (any HealthWorkoutDeletionSourceProtocol)?
    ) -> any HealthWorkoutDeletionSourceProtocol {
        if let override {
            return override
        }
        guard scenario == .empty else { return FakeHealthWorkoutDeletionSource() }
        #if canImport(HealthKit)
            return AppleHealthKitDataSource()
        #else
            return FakeHealthWorkoutDeletionSource()
        #endif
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
        await retryPendingWorkoutDeletions()
        guard !coordinator.state.draft.isActive, let starterRecommendation else { return }
        var updated = coordinator.state
        updated.recommendation = starterRecommendation
        updated.isSuggestionKept = false
        coordinator.state = updated
    }

    func deleteHistoricalWorkout(id: UUID) async {
        guard !state.isSaving, state.history.contains(where: { $0.id == id }) else { return }
        state.isSaving = true
        defer { state.isSaving = false }
        let deleter = healthWorkoutDeleter
        do {
            let progress = try await deletionCoordinator.delete(id: id) { workoutID in
                try await deleter.deleteBioCoachWorkout(id: workoutID)
            }
            if !progress.localDeletionPending {
                state.history.removeAll { $0.id == id }
            }
            if progress.isPending {
                pendingWorkoutDeletionIDs.insert(id)
                state.refreshNotice = "Workout deletion is pending. Bio-Coach will retry the remaining copy."
            } else {
                pendingWorkoutDeletionIDs.remove(id)
                state.refreshNotice = "Workout deleted from Bio-Coach. "
                    + "Any Bio-Coach-created Apple Health copy was removed."
            }
        } catch {
            state.refreshNotice = "Workout deletion could not be recorded. Your history is unchanged."
        }
    }

    func retryPendingWorkoutDeletions() async {
        let deleter = healthWorkoutDeleter
        do {
            let progress = try await deletionCoordinator.retryPending { workoutID in
                try await deleter.deleteBioCoachWorkout(id: workoutID)
            }
            for item in progress where !item.localDeletionPending {
                state.history.removeAll { $0.id == item.id }
            }
            pendingWorkoutDeletionIDs = Set(progress.filter(\.isPending).map(\.id))
            if !pendingWorkoutDeletionIDs.isEmpty {
                state.refreshNotice = "Workout deletion is pending. Bio-Coach will retry the remaining copy."
            } else if !progress.isEmpty {
                state.refreshNotice = "Pending workout deletions are complete."
            }
        } catch {
            state.refreshNotice = "Pending workout deletions could not be checked."
        }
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

    func startWorkout(
        isMinimumViableSession: Bool,
        venueID: String? = nil,
        recommendation: TrainingRecommendation? = nil
    ) {
        if coordinator.hasLoadedHistory, !coordinator.state.isLoading {
            coordinator.startWorkout(
                isMinimumViableSession: isMinimumViableSession,
                venueID: venueID,
                recommendation: recommendation
            )
        } else {
            Task {
                await coordinator.startWorkoutWhenReady(
                    isMinimumViableSession: isMinimumViableSession,
                    venueID: venueID,
                    recommendation: recommendation
                )
            }
        }
    }

    func updateDraftVenue(_ venueID: String?) {
        coordinator.updateDraftVenue(venueID)
    }

    func setDraftMembershipEligibility(_ membershipID: String, confirmed: Bool) {
        coordinator.setDraftMembershipEligibility(membershipID, confirmed: confirmed)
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
