import BioCoachDomain
import SwiftUI

struct DashboardInsightsView: View {
    @Environment(\.dismiss) private var dismiss
    let showsSampleData: Bool
    let findings: [CorrelationFinding]
    let snapshots: [DailyHealthSnapshot]
    let plans: [PlannedActivityBlock]
    let strengthScore: Int
    var selectedPillar: BioPillar?
    var scores: CoachPillarScores?
    @EnvironmentObject private var trialController: CoachingTrialController

    var body: some View {
        NavigationStack {
            List {
                if let pillar = selectedPillar {
                    pillarExplanationSection(pillar)
                }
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
                LongTermGoalStrategySection(
                    controller: trialController,
                    snapshots: snapshots,
                    plans: plans,
                    strengthScore: strengthScore
                )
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

    private func pillarExplanationSection(_ pillar: BioPillar) -> some View {
        Section("Why this score?") {
            HStack(spacing: BioSpacing.sm) {
                Image(systemName: pillar.systemImage)
                    .font(.body.weight(.semibold))
                    .bioIconBadge(color: pillar.color, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(pillar.fullTitle)
                        .font(.headline)
                    Text(pillarScoreText(for: pillar))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(pillar.color)
                }
            }
            Text(pillarExplanation(for: pillar))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func pillarScoreText(for pillar: BioPillar) -> String {
        guard let scores else { return "No data" }
        let value: Int? = switch pillar {
        case .physique:
            snapshots.contains { !$0.workouts.isEmpty || $0.nutrition?.isComplete == true }
                ? scores.physique : nil
        case .longevity:
            snapshots.contains {
                $0.sleep != nil || $0.measuredSteps != nil || $0.restingHeartRateBpm != nil || $0
                    .hrvMilliseconds != nil
            } ? scores.longevity : nil
        case .strength:
            snapshots.contains { !$0.workouts.isEmpty } ? scores.strength : nil
        case .consistency:
            snapshots.contains { !$0.workouts.isEmpty || $0.measuredSteps != nil || $0.mood != nil }
                ? scores.consistency : nil
        case .readiness:
            snapshots.contains {
                $0.mood != nil || $0.sleep != nil || $0.restingHeartRateBpm != nil || $0
                    .hrvMilliseconds != nil
            } ? scores.readiness : nil
        }
        return value.map { "\($0) / 100" } ?? "No data"
    }

    private func pillarExplanation(for pillar: BioPillar) -> String {
        switch pillar {
        case .physique:
            "Combines completed strength sessions with complete protein and calorie logs."
        case .longevity:
            "Reflects measured daily steps, sleep duration, resting heart rate, and HRV."
        case .strength:
            "Tracks logged working sets, target RIR effort, and progressive load across sessions."
        case .consistency:
            "Rewards steady workouts, active days, and check-ins without streak resets."
        case .readiness:
            "Blends your sleep quality, heart recovery signals, mood, energy, and stress."
        }
    }
}
