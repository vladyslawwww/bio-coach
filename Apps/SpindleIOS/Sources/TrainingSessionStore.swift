import SpindleDomain
import SpindlePersistence
import SwiftUI

/// Thin SwiftUI ObservableObject adapter over `TrainingSessionCoordinator`.
@MainActor
final class TrainingSessionStore: ObservableObject {
    static let localRepository = FileWorkoutSessionRepository(
        file: URL.applicationSupportDirectory.appending(path: "Spindle/workouts.json")
    )

    let coordinator: TrainingSessionCoordinator

    init(scenario: AppLaunchScenario?) {
        coordinator = TrainingSessionCoordinator(
            mode: Self.mode(for: scenario),
            repository: Self.repository(for: scenario),
            gymRepository: scenario == nil ? .local : GymSettingsRepository(
                file: nil, initial: AppLaunchScenario.fixtureGyms
            )
        )
        coordinator.onStateWillChange = { [weak self] in
            self?.objectWillChange.send()
        }
    }

    var state: TrainingSessionState {
        coordinator.state
    }

    var currencyCode: String {
        Locale.current.currency?.identifier ?? "USD"
    }

    var gymROI: GymMembershipROI {
        state.gymROI(now: Date(), currencyCode: currencyCode)
    }

    func loadHistory() async {
        await coordinator.loadHistory()
    }

    func saveGymFee(_ monthlyFee: Double) async -> Bool {
        var gyms = state.gyms
        gyms.setMonthlyFee(monthlyFee)
        return await coordinator.updateGyms(gyms)
    }

    private static func mode(for scenario: AppLaunchScenario?) -> TrainingScreenMode {
        switch scenario {
        case .offline: .offline
        case .error: .error
        default: .live
        }
    }

    private static func repository(
        for scenario: AppLaunchScenario?
    ) -> any WorkoutSessionRepositoryProtocol {
        switch scenario {
        case nil: localRepository
        case .populated: InMemoryWorkoutSessionRepository(initial: AppLaunchScenario.fixtureWorkouts)
        case .todayPopulated:
            InMemoryWorkoutSessionRepository(initial: AppLaunchScenario.todayFixtureWorkouts)
        case .todayMilestones, .todayRecaps:
            InMemoryWorkoutSessionRepository(initial: AppLaunchScenario.milestoneFixtureWorkouts)
        default: InMemoryWorkoutSessionRepository()
        }
    }
}
