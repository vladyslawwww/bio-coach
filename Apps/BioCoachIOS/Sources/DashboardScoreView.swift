import BioCoachDomain
import SwiftUI

struct DashboardScoreView: View {
    let scores: CoachPillarScores?
    let showsSampleData: Bool
    let inspect: () -> Void

    var body: some View {
        if let scores {
            if showsSampleData {
                Text("Sample data")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            summary(scores)
        } else {
            Text("No health and training history yet")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.overallScore)
        }
    }

    private func summary(_ scores: CoachPillarScores) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Overall Score: \(scores.overall)")
                .font(.title2.bold())
                .accessibilityIdentifier(AccessibilityID.overallScore)
            scoreGauge("Physique", value: scores.physique)
                .accessibilityIdentifier(AccessibilityID.physique)
            scoreGauge("Longevity", value: scores.longevity)
                .accessibilityIdentifier(AccessibilityID.longevity)
            scoreGauge("Strength", value: scores.strength)
                .accessibilityIdentifier(AccessibilityID.strength)
            scoreGauge("Consistency", value: scores.consistency)
                .accessibilityIdentifier(AccessibilityID.consistency)
            scoreGauge("Readiness & Mind", value: scores.readiness)
                .accessibilityIdentifier(AccessibilityID.readiness)
            Button("Inspect Data", action: inspect)
                .accessibilityIdentifier(AccessibilityID.inspectButton)
        }
        .padding()
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 16))
    }

    private func scoreGauge(_ title: LocalizedStringKey, value: Int) -> some View {
        Gauge(value: Double(value), in: 0 ... 100) {
            Text(title)
        } currentValueLabel: {
            Text(value, format: .number)
        }
        .gaugeStyle(.accessoryLinearCapacity)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
