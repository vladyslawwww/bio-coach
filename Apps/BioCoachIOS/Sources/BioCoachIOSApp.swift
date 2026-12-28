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
    let launchScenario = AppLaunchScenario.current()
    let watchReceiver = WatchConnectivityReceiver(
        receiver: WatchSessionIngestor(
            sink: WatchWorkoutSink(repository: TrainingSessionStore.localRepository)
        )
    )

    var body: some Scene {
        WindowGroup {
            MainTabsView(
                scenario: launchScenario,
                health: makeHealthStore()
            )
            .task {
                if launchScenario == nil {
                    watchReceiver.activate()
                }
            }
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
