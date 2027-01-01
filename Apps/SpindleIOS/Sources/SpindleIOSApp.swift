import SpindlePersistence
import SwiftUI

@main
struct SpindleIOSApp: App {
    @UIApplicationDelegateAdaptor(SpindleAppDelegate.self) private var delegate
    @State private var pendingRestore = PendingRestore()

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
    }
}
