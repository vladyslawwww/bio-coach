import BioCoachAnalytics
import BioCoachDomain
import Charts
import SwiftUI

struct ScoreTrendView: View {
    let snapshots: [DailyHealthSnapshot]

    var body: some View {
        if snapshots.count > 1 {
            let trend = snapshots.sorted { $0.day < $1.day }.map { snapshot in
                (day: snapshot.day, score: PillarScoringEngine().score(window: [snapshot]).overall)
            }
            Section("Overall score by day") {
                Chart(trend, id: \.day) { point in
                    LineMark(
                        x: .value("Day", point.day, unit: .day),
                        y: .value("Score", point.score)
                    )
                    PointMark(
                        x: .value("Day", point.day, unit: .day),
                        y: .value("Score", point.score)
                    )
                }
                .chartYScale(domain: 0 ... 100)
                .frame(minHeight: 160)
                .accessibilityLabel("Overall score by day")
            }
        }
    }
}
