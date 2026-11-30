import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync

extension TrainingSessionStore {
    static func defaultDemoVerifier(for scenario: AppLaunchScenario) -> any ExerciseDemoVerificationProtocol {
        if scenario == .empty, AppLaunchScenario.current() == nil {
            return YouTubeExerciseDemoVerifier()
        }
        return FixtureExerciseDemoVerifier(evidence: [])
    }

    static func resolveWorkoutRepository(
        scenario: AppLaunchScenario,
        override: (any WorkoutSessionRepositoryProtocol)?
    ) -> any WorkoutSessionRepositoryProtocol {
        if let override {
            return override
        }
        return scenario == .empty ? localRepository : InMemoryWorkoutSessionRepository()
    }

    static func resolvePlanRepository(
        scenario: AppLaunchScenario,
        override: (any TrainingPlanRepositoryProtocol)?
    ) -> any TrainingPlanRepositoryProtocol {
        if let override {
            return override
        }
        return scenario == .empty ? localPlanRepository : InMemoryTrainingPlanRepository()
    }

    static func resolveDraftRepository(
        scenario: AppLaunchScenario,
        override: (any TrainingDraftRepositoryProtocol)?
    ) -> any TrainingDraftRepositoryProtocol {
        if let override {
            return override
        }
        return scenario == .empty ? localDraftRepository : InMemoryTrainingDraftRepository()
    }

    static func resolveTombstoneStore(
        scenario: AppLaunchScenario,
        override: (any WorkoutDeletionTombstoneStoreProtocol)?
    ) -> any WorkoutDeletionTombstoneStoreProtocol {
        if let override {
            return override
        }
        return scenario == .empty ? localDeletionTombstones : InMemoryWorkoutDeletionTombstoneStore()
    }

    static func resolveHealthWorkoutDeleter(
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
}
