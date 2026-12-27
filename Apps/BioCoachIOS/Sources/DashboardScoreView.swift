import BioCoachDomain
import SwiftUI

struct DashboardScoreView: View {
    let scores: CoachPillarScores?
    let showsSampleData: Bool
    let inspect: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BioSpacing.sm) {
            if showsSampleData {
                Text("Sample data")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Text("Five pillars")
                    .font(.headline)
                Spacer()
                if let scores {
                    Text("Overall \(scores.overall)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(BioColor.strength)
                }
            }
            BioPillarRingStrip(items: ringItems, onSelect: { _ in inspect() })
            if scores == nil {
                Text("No health and training history yet")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Button("Inspect Data", action: inspect)
                .accessibilityIdentifier(AccessibilityID.inspectButton)
        }
        .padding(BioSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bioCardChrome()
        .accessibilityIdentifier(AccessibilityID.overallScore)
    }

    private var ringItems: [BioPillarScoreItem] {
        [
            BioPillarScoreItem(
                pillar: .physique,
                score: scores?.physique,
                accessibilityIdentifier: AccessibilityID.physique
            ),
            BioPillarScoreItem(
                pillar: .longevity,
                score: scores?.longevity,
                accessibilityIdentifier: AccessibilityID.longevity
            ),
            BioPillarScoreItem(
                pillar: .strength,
                score: scores?.strength,
                accessibilityIdentifier: AccessibilityID.strength
            ),
            BioPillarScoreItem(
                pillar: .consistency,
                score: scores?.consistency,
                accessibilityIdentifier: AccessibilityID.consistency
            ),
            BioPillarScoreItem(
                pillar: .readiness,
                score: scores?.readiness,
                accessibilityIdentifier: AccessibilityID.readiness
            ),
        ]
    }
}
