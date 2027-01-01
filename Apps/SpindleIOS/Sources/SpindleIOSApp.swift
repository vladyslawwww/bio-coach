import SpindleDomain
import SpindlePersistence
import SpindleSync
import SwiftUI

private struct WatchWorkoutSink: WatchSessionSinkProtocol {
    let repository: any WorkoutSessionRepositoryProtocol

    func containsSession(id: UUID) async throws -> Bool {
        try await repository.fetch(id: id) != nil
    }

    func saveSession(_ session: WorkoutSession) async throws {
        try await repository.upsert(session)
        NotificationCenter.default.post(name: .spindleWatchWorkoutSaved, object: nil)
    }
}

@main
struct SpindleIOSApp: App {
    @UIApplicationDelegateAdaptor(SpindleAppDelegate.self) private var delegate
    @State private var pendingRestore = PendingRestore()
    let watchReceiver = WatchConnectivityReceiver(
        receiver: WatchSessionIngestor(
            sink: WatchWorkoutSink(repository: TrainingSessionStore.localRepository)
        )
    )

    init() {
        SpindleNavigationType.apply()
        if AppLaunchScenario.current() == nil {
            pendingRestore.isWaiting = AppBackupStore.restorePreparedBackup()
        }
    }

    var body: some Scene {
        WindowGroup {
            if pendingRestore.isWaiting {
                PendingRestoreView().environment(pendingRestore)
            } else {
                root.environment(pendingRestore)
            }
        }
    }

    private var root: some View {
        AppRootView(
            scenario: delegate.scenario,
            health: delegate.health,
            measurements: delegate.measurements,
            refreshAppleHealth: { await delegate.refreshAppleHealth() },
            updateHealthObservation: { await delegate.updateHealthObservation(enabled: $0) }
        )
        .task {
            if delegate.scenario == nil {
                watchReceiver.activate()
            }
        }
    }
}
