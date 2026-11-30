import BioCoachDomain
import SwiftUI

struct DashboardInsightsView: View {
    @Environment(\.dismiss) private var dismiss
    let showsSampleData: Bool
    let findings: [CorrelationFinding]
    let snapshots: [DailyHealthSnapshot]
    @EnvironmentObject private var trialController: CoachingTrialController

    var body: some View {
        NavigationStack {
            List {
                ScoreTrendView(snapshots: snapshots)
                Section("Observed Patterns") {
                    if showsSampleData {
                        Text("Sample data")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier(AccessibilityID.insightsSampleLabel)
                    }
                    if findings.isEmpty {
                        Text("No pattern found in the available history.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(findings) { finding in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(finding.triggerSummary).font(.headline)
                            Text(finding.outcomeSummary)
                            Text(
                                "Based on \(finding.sampleSize) day pairs. Other factors may matter."
                            )
                            .foregroundStyle(.secondary)
                            Text(finding.actionableNudge)
                        }
                    }
                }
                CoachingTrialPanel(
                    controller: trialController,
                    findings: findings,
                    showsWeeklyDetails: true
                )
            }
            .safeAreaInset(edge: .top) {
                Text("Insights")
                    .font(.headline)
                    .accessibilityIdentifier(AccessibilityID.insightsTitle)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.closeInsightsButton)
                }
            }
        }
    }
}
