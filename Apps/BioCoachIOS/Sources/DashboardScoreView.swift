import BioCoachDomain
import SwiftUI

struct DashboardScoreView: View {
    let scores: CoachPillarScores?
    let snapshots: [DailyHealthSnapshot]
    let showsSampleData: Bool
    let onSelectPillar: (BioPillar) -> Void
    let inspect: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BioSpacing.md) {
            HStack(alignment: .center, spacing: BioSpacing.xs) {
                Text("Five pillars")
                    .font(.headline)
                if showsSampleData {
                    Text("Sample")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(BioColor.consistency)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(BioColor.consistency.opacity(0.14)))
                }
                Spacer()
                if let scores {
                    Text("Overall \(scores.overall)")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(BioColor.strength)
                }
            }
            BioPillarRingStrip(items: ringItems, onSelect: onSelectPillar)
            if scores == nil {
                Text("No health and training history yet")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Divider()
            Button(action: inspect) {
                HStack {
                    Text("Inspect Data")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(BioColor.strength)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.inspectButton)
        }
        .padding(BioSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bioCardChrome()
        .accessibilityIdentifier(AccessibilityID.overallScore)
    }

    private var hasWorkouts: Bool {
        snapshots.contains { !$0.workouts.isEmpty }
    }

    private var hasPhysiqueEvidence: Bool {
        hasWorkouts || snapshots.contains { $0.nutrition?.isComplete == true }
    }

    private var hasLongevityEvidence: Bool {
        snapshots.contains {
            $0.sleep != nil || $0.measuredSteps != nil || $0.restingHeartRateBpm != nil || $0
                .hrvMilliseconds != nil
        }
    }

    private var hasConsistencyEvidence: Bool {
        hasWorkouts || snapshots.contains { $0.measuredSteps != nil || $0.mood != nil }
    }

    private var hasReadinessEvidence: Bool {
        snapshots.contains {
            $0.mood != nil || $0.sleep != nil || $0.restingHeartRateBpm != nil || $0.hrvMilliseconds != nil
        }
    }

    private var ringItems: [BioPillarScoreItem] {
        [
            BioPillarScoreItem(
                pillar: .physique,
                score: hasPhysiqueEvidence ? scores?.physique : nil,
                accessibilityIdentifier: AccessibilityID.physique
            ),
            BioPillarScoreItem(
                pillar: .longevity,
                score: hasLongevityEvidence ? scores?.longevity : nil,
                accessibilityIdentifier: AccessibilityID.longevity
            ),
            BioPillarScoreItem(
                pillar: .strength,
                score: hasWorkouts ? scores?.strength : nil,
                accessibilityIdentifier: AccessibilityID.strength
            ),
            BioPillarScoreItem(
                pillar: .consistency,
                score: hasConsistencyEvidence ? scores?.consistency : nil,
                accessibilityIdentifier: AccessibilityID.consistency
            ),
            BioPillarScoreItem(
                pillar: .readiness,
                score: hasReadinessEvidence ? scores?.readiness : nil,
                accessibilityIdentifier: AccessibilityID.readiness
            ),
        ]
    }
}
