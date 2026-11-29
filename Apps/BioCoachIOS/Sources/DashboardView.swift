import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import SwiftUI

struct DashboardView: View {
    @Binding var scenario: AppLaunchScenario
    @Binding var selectedTab: Int
    let snapshots: [DailyHealthSnapshot]
    let starterWeek: StarterWeek?
    let planChanges: [ActivityPlanChange]
    let canUndoPlanChange: Bool
    let onUndoPlanChange: (ActivityPlanChange) -> Void

    @State private var hasCheckedInToday = false
    @State private var activeSheet: DashboardSheet?

    private enum DashboardSheet: String, Identifiable {
        case insights
        case coach

        var id: Self {
            self
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Bio-Coach")
                        .font(.largeTitle.bold())
                        .accessibilityIdentifier(AccessibilityID.rootTitle)
                    if let banner = scenario.bannerMessage {
                        Text(banner)
                            .font(.callout)
                            .padding(12)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                            .accessibilityIdentifier(AccessibilityID.statusBanner)
                    }
                    actionControls
                    if !planChanges.isEmpty {
                        ActivityPlanChangeSummary(
                            changes: planChanges,
                            canUndoLatest: canUndoPlanChange,
                            onUndo: onUndoPlanChange
                        )
                        .padding()
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                    }
                    if let starterWeek {
                        StarterWeekSection(week: starterWeek) { selectedTab = 2 }
                    }
                    Button("Strength Training") { selectedTab = 2 }
                        .accessibilityIdentifier(AccessibilityID.trainingLink)
                    Button("Plan an Activity") { selectedTab = 3 }
                        .accessibilityIdentifier(AccessibilityID.calendarLink)
                    Button("Daily Coach") { activeSheet = .coach }
                        .accessibilityIdentifier(AccessibilityID.coachButton)
                    DashboardScoreView(scores: scores, showsSampleData: scenario != .empty) {
                        activeSheet = .insights
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .sheet(item: $activeSheet) { sheet in
                let findings = CausalityCorrelationEngine().analyzeHealthPatterns(snapshots: snapshots)
                switch sheet {
                case .insights:
                    DashboardInsightsView(
                        showsSampleData: scenario != .empty,
                        findings: findings,
                        snapshots: snapshots
                    )
                case .coach:
                    DailyCoachView(
                        brief: OfflineDailyCoach().brief(scores: scores, finding: findings.first),
                        request: scores.map {
                            CoachingBriefRequest(
                                scores: $0,
                                findings: findings,
                                gymROI: nil,
                                userGoalNote: ""
                            )
                        },
                        showsSampleData: scenario != .empty
                    )
                }
            }
        }
    }

    private var scores: CoachPillarScores? {
        snapshots.isEmpty ? nil : PillarScoringEngine().score(window: snapshots)
    }

    @ViewBuilder
    private var actionControls: some View {
        if scenario == .error {
            Button("Retry Sync") {
                hasCheckedInToday = false
                scenario = .populated
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.retryButton)
        } else if hasCheckedInToday {
            Text("Checked in today")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button("Undo Check-In") {
                hasCheckedInToday = false
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AccessibilityID.undoLogButton)
        } else {
            Button("Quick Check-In") {
                if scenario == .empty {
                    selectedTab = 1
                } else {
                    hasCheckedInToday = true
                }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.quickLogButton)
        }
    }
}
