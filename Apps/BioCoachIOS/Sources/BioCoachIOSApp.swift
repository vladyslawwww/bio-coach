import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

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

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Bio-Coach")
                    .font(.largeTitle.bold())
                Text("Overall Score: \(scores.overall)")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
    }
}
