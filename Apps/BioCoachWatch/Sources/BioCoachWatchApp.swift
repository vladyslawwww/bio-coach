import BioCoachDomain
import SwiftUI

@main
struct BioCoachWatchApp: App {
    var body: some Scene {
        WindowGroup {
            WatchRootView()
        }
    }
}

private struct WatchRootView: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("Bio-Coach")
                .font(.headline)
            Text("Ready to log sets")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
