import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

enum AccessibilityID {
    static let rootTitle = "biocoach.root.title"
    static let overallScore = "biocoach.root.overallScore"
    static let quickLogButton = "biocoach.root.quickLogButton"
}

@main
struct BioCoachIOSApp: App {
    private let initialScores = PillarScoringEngine().score(window: [])

    var body: some Scene {
        WindowGroup {
            ContentView(scores: initialScores)
        }
    }
}

private struct ContentView: View {
    let scores: CoachPillarScores
    @State private var quickCheckInCount = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Bio-Coach")
                    .font(.largeTitle.bold())
                    .accessibilityIdentifier(AccessibilityID.rootTitle)
                Text("Overall Score: \(scores.overall)")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityID.overallScore)
                Button("Quick Check-In (\(quickCheckInCount))") {
                    quickCheckInCount += 1
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.quickLogButton)
            }
            .padding()
        }
    }
}
