import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension TrainingSessionStore {
    static func initialMode(for scenario: AppLaunchScenario) -> TrainingScreenMode {
        switch scenario {
        case .offline: .offline
        case .error: .error
        default: .live
        }
    }

    static func currentTime(for _: AppLaunchScenario) -> @Sendable () -> Date {
        { Date() }
    }

    static func defaultDemoVerifier(for _: AppLaunchScenario) -> any ExerciseDemoVerificationProtocol {
        FixtureExerciseDemoVerifier(evidence: [])
    }

    static func resolveWorkoutRepository(
        scenario: AppLaunchScenario,
        override: (any WorkoutSessionRepositoryProtocol)?
    ) -> any WorkoutSessionRepositoryProtocol {
        if let override {
            return override
        }
        if scenario == .populated {
            return InMemoryWorkoutSessionRepository(initial: AppLaunchScenario.fixtureWorkouts)
        }
        if scenario == .todayPopulated {
            return InMemoryWorkoutSessionRepository(initial: AppLaunchScenario.todayFixtureWorkouts)
        }
        return scenario == .empty && AppLaunchScenario.current() == nil
            ? localRepository
            : InMemoryWorkoutSessionRepository()
    }

    static func resolvePlanRepository(
        scenario: AppLaunchScenario,
        override: (any TrainingPlanRepositoryProtocol)?
    ) -> any TrainingPlanRepositoryProtocol {
        if let override {
            return override
        }
        return scenario == .empty && AppLaunchScenario.current() == nil
            ? localPlanRepository
            : InMemoryTrainingPlanRepository()
    }

    static func resolveDraftRepository(
        scenario: AppLaunchScenario,
        override: (any TrainingDraftRepositoryProtocol)?
    ) -> any TrainingDraftRepositoryProtocol {
        if let override {
            return override
        }
        return scenario == .empty && AppLaunchScenario.current() == nil
            ? localDraftRepository
            : InMemoryTrainingDraftRepository()
    }

    static func resolveTombstoneStore(
        scenario: AppLaunchScenario,
        override: (any WorkoutDeletionTombstoneStoreProtocol)?
    ) -> any WorkoutDeletionTombstoneStoreProtocol {
        if let override {
            return override
        }
        return scenario == .empty && AppLaunchScenario.current() == nil
            ? localDeletionTombstones
            : InMemoryWorkoutDeletionTombstoneStore()
    }

    static func resolveHealthWorkoutDeleter(
        scenario: AppLaunchScenario,
        override: (any HealthWorkoutDeletionSourceProtocol)?
    ) -> any HealthWorkoutDeletionSourceProtocol {
        if let override {
            return override
        }
        guard scenario == .empty, AppLaunchScenario.current() == nil else {
            return FakeHealthWorkoutDeletionSource()
        }
        #if canImport(HealthKit)
            return AppleHealthKitDataSource()
        #else
            return FakeHealthWorkoutDeletionSource()
        #endif
    }
}
