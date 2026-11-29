import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

private struct WatchWorkoutSink: WatchSessionSinkProtocol {
    let repository: any WorkoutSessionRepositoryProtocol

    func containsSession(id: UUID) async throws -> Bool {
        try await repository.fetch(id: id) != nil
    }

    func saveSession(_ session: WorkoutSession) async throws {
        try await repository.upsert(session)
        NotificationCenter.default.post(name: .bioCoachWatchWorkoutSaved, object: nil)
    }
}

@main
struct BioCoachIOSApp: App {
    private let launchScenario = AppLaunchScenario.current()
    private let watchReceiver = WatchConnectivityReceiver(
        receiver: WatchSessionIngestor(sink: WatchWorkoutSink(repository: TrainingSessionStore
                .localRepository))
    )

    var body: some Scene {
        WindowGroup {
            switch launchScenario {
            case .training, .trainingOffline, .trainingError:
                TrainingView()
            case .calendarPlan, .calendarOffline:
                NavigationStack {
                    CalendarPlanView(persists: false, startsOffline: launchScenario == .calendarOffline)
                }
            case .intake, .intakePopulated, .intakeOffline, .intakeError, .intakeComplete,
                 .intakeSourcesMissing, .intakeSourcesDenied:
                intakeScenarioContent(launchScenario)
            default:
                rootContent()
            }
        }
    }

    @ViewBuilder
    private func intakeScenarioContent(_ scenario: AppLaunchScenario?) -> some View {
        let answers = intakeScenarioAnswers(scenario)
        IntakeGateView(
            profileID: "synthetic-intake-profile",
            store: IntakeDraftStore(file: nil),
            healthStore: scenario == .intakeSourcesMissing || scenario == .intakeSourcesDenied
                ? HealthStore.makeForScenario(scenario ?? .intake)
                : nil,
            requiresSourceSetup: scenario == .intakeSourcesMissing || scenario == .intakeSourcesDenied,
            initialAnswers: answers,
            isOffline: scenario == .intakeOffline,
            startsWithLoadError: scenario == .intakeError
        ) {
            ContentView(
                initialScenario: .empty,
                health: HealthStore.makeForScenario(.empty),
                loadsDeviceWorkouts: false
            )
        }
    }

    private func intakeScenarioAnswers(_ scenario: AppLaunchScenario?) -> [IntakeQuestion: String] {
        switch scenario {
        case .intakePopulated:
            [.goals: "Build strength"]
        case .intakeComplete:
            [
                .goals: "Improve strength",
                .schedule: "Two flexible days",
                .equipment: "Home equipment",
                .constraints: "Keep sessions brief",
                .currentTraining: "Restarting after a break",
                .eatingHabits: "Mostly home-cooked meals",
                .sleep: "Schedule varies",
                .supplements: "None currently",
                .recurringObstacles: "Getting started can be hard",
            ]
        case .empty, .intake, .intakeOffline, .intakeError, .populated, .lateBedtimeAlert,
             .adhdLowEnergy, .offline, .error, .training, .trainingOffline, .trainingError,
             .calendarPlan, .calendarOffline, .healthEmpty, .healthPopulated,
             .healthPermissionNotDetermined, .healthPermissionDenied, .healthOffline, .healthError,
             .intakeSourcesMissing, .intakeSourcesDenied, nil:
            [:]
        }
    }

    @ViewBuilder
    private func rootContent() -> some View {
        if launchScenario == nil {
            let healthStore = makeHealthStore()
            IntakeGateView(
                profileID: "primary",
                store: .local,
                healthStore: healthStore,
                requiresSourceSetup: true
            ) {
                ContentView(
                    initialScenario: .empty,
                    health: healthStore,
                    loadsDeviceWorkouts: true
                )
            }
            .task { watchReceiver.activate() }
        } else {
            ContentView(
                initialScenario: launchScenario ?? .empty,
                health: makeHealthStore(),
                loadsDeviceWorkouts: false
            )
        }
    }

    private func makeHealthStore() -> HealthStore {
        #if DEBUG
            if let launchScenario {
                return HealthStore.makeForScenario(launchScenario)
            }
        #endif
        return HealthStore.makeLive()
    }
}
