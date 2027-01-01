import SpindlePersistence
import SwiftUI

/// Whether a restore waits for the next launch.
@MainActor
@Observable
final class PendingRestore {
    var isWaiting = false
}

/// Takes the place of the app while a restore waits, because anything logged now would be replaced.
struct PendingRestoreView: View {
    @Environment(PendingRestore.self) private var pendingRestore
    @AppStorage(SpindleAppearance.storageKey) private var appearance = SpindleAppearance.indigo
    @State private var cancelFailed = false

    var body: some View {
        ContentUnavailableView {
            Label("Close Spindle to finish", systemImage: "arrow.counterclockwise")
        } description: {
            Text(
                "Swipe up from the bottom of the screen and hold, swipe Spindle away, then open it again. "
                    + "Your backup will be there."
            )
        } actions: {
            Button("Cancel the restore", action: cancel)
                .buttonStyle(SpindleSecondaryButtonStyle())
        }
        .foregroundStyle(SpindleColor.ink, SpindleColor.inkMuted)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SpindleColor.ground)
        .preferredColorScheme(appearance.colorScheme)
        .alert("Could not cancel the restore. Try again.", isPresented: $cancelFailed) {}
    }

    private func cancel() {
        do {
            try AppBackupStore.app?.cancelRestore()
            pendingRestore.isWaiting = false
        } catch {
            cancelFailed = true
        }
    }
}
