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
    static let localPlanRepository = FileTrainingPlanRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/training-plan.json")
    )
    static let localDraftRepository = FileTrainingDraftRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/active-training-draft.json")
    )
    static let localDeletionTombstones = FileWorkoutDeletionTombstoneRepository(
        file: URL.applicationSupportDirectory.appending(path: "BioCoach/deleted-workouts.json")
    )

    let coordinator: TrainingSessionCoordinator
    private let deletionCoordinator: WorkoutHistoryDeletionCoordinator
    private let healthWorkoutDeleter: any HealthWorkoutDeletionSourceProtocol
    let demoVerifier: any ExerciseDemoVerificationProtocol
    @Published private(set) var pendingWorkoutDeletionIDs: Set<UUID> = []
    /// FAC-47: labeled fallback when configured official public sources cannot be reached; saved evidence
    /// unchanged.
    @Published var venuePublicEvidenceNotice: String?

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
        coordinator = TrainingSessionCoordinator(
            mode: Self.initialMode(for: scenario),
            repository: resolvedRepo,
            planRepository: resolvedPlanRepo,
            draftRepository: resolvedDraftRepo,
            routinePauseIsActive: Self.routinePauseCheck(for: scenario),
            now: Self.currentTime(for: scenario)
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
        await seedReleaseProofVenue()
        await retryPendingWorkoutDeletions()
        guard let starterRecommendation else { return }
        coordinator.applyStarterRecommendationIfNeeded(starterRecommendation)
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
}

extension TrainingSessionStore {
    func startPlannedWorkout(
        day: MesocycleDay,
        context: PlannedMesocycleSession,
        isMinimumViableSession: Bool,
        weeklyCompletedSets: [MuscleGroup: Double] = [:],
        remainingDays: [MesocycleDay] = []
    ) {
        coordinator.startPlannedWorkout(
            day: day,
            context: context,
            isMinimumViableSession: isMinimumViableSession,
            weeklyCompletedSets: weeklyCompletedSets,
            remainingDays: remainingDays
        )
    }

    func selectCatalogExercise(_ definition: ExerciseDefinition) {
        coordinator.selectCatalogExercise(definition)
    }

    func applyPlannedSlot(_ slot: PlannedExerciseSlot) {
        coordinator.applyPlannedSlot(slot)
    }
}
