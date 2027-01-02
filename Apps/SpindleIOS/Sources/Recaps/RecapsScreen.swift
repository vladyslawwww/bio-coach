import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// What recaps are made from.
struct RecapSource: Equatable {
    let input: HistoricalAnalytics3DEngine.Input
    let thresholds: PillarGoalThresholds
    let bodyGoal: BodyGoal?
    let hiddenPatterns: Set<String>

    /// Off the main thread, because a year is searched for patterns.
    @concurrent
    func recaps() async -> [PersonalRecap] {
        PersonalRecap.available(
            input: input, thresholds: thresholds, bodyGoal: bodyGoal, hiddenPatterns: hiddenPatterns
        )
    }
}

/// Shows the recaps once they are ready, and again when the data changes.
struct RecapsScreen: View {
    let source: RecapSource
    let isInFront: Bool
    let onAskClew: (String) -> Void

    @State private var recaps: [PersonalRecap]?

    var body: some View {
        Group {
            if let recaps {
                RecapsView(recaps: recaps, isInFront: isInFront, onAskClew: onAskClew)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .spindleCanvasBackground()
                    .navigationTitle("Recaps")
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
        .task(id: source) {
            let found = await source.recaps()
            if !Task.isCancelled {
                recaps = found
            }
        }
    }
}
