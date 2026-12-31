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
    @UIApplicationDelegateAdaptor(AppleHealthAppDelegate.self) private var healthDelegate
    let watchReceiver = WatchConnectivityReceiver(
        receiver: WatchSessionIngestor(
            sink: WatchWorkoutSink(repository: TrainingSessionStore.localRepository)
        )
    )

    init() {
        SpindleNavigationType.apply()
    }

    var body: some Scene {
        WindowGroup {
            root
        }
    }

    private var root: some View {
        AppRootView(
            scenario: healthDelegate.scenario,
            health: healthDelegate.health,
            measurements: healthDelegate.measurements,
            refreshAppleHealth: { await healthDelegate.refreshAppleHealth() },
            updateHealthObservation: { await healthDelegate.updateHealthObservation(enabled: $0) }
        )
        .task {
            if healthDelegate.scenario == nil {
                watchReceiver.activate()
            }
        }
    }
}
