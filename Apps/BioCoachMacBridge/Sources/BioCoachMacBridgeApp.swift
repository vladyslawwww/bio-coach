import BioCoachCoach
import SwiftUI

@main
struct BioCoachMacBridgeApp: App {
    var body: some Scene {
        MenuBarExtra("Bio-Coach Bridge", systemImage: "figure.strengthtraining.traditional") {
            Text("Backend: \(CoachBackendKind.macCompanionBridge.rawValue)")
                .padding()
        }
    }
}
