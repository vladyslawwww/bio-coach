import SpindlePersistence
import SwiftUI

/// Blocks the app while a restore waits, because anything logged now would be replaced.
private struct PendingRestoreView: View {
    @Binding var isPresented: Bool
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
                .buttonStyle(.bordered)
        }
        .alert("Could not cancel the restore. Try again.", isPresented: $cancelFailed) {}
    }

    private func cancel() {
        do {
            try AppBackupStore.app?.cancelRestore()
            isPresented = false
        } catch {
            cancelFailed = true
        }
    }
}

extension View {
    func pendingRestoreCover(isPresented: Binding<Bool>) -> some View {
        fullScreenCover(isPresented: isPresented) { PendingRestoreView(isPresented: isPresented) }
    }
}
