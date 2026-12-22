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
    let trainingStore: TrainingSessionStore
    let activityPlans: [PlannedActivityBlock]
    let todayPlans: [PlannedActivityBlock]
    let planChanges: [ActivityPlanChange]
    var activityMatches: [ActivityMatch] = []
    let canUndoPlanChange: Bool
    let onUndoPlanChange: (ActivityPlanChange) -> Void
    let wellnessStore: WellnessRoutineStore
    let recoveryActions: RecoveryReminderActionsPresentation
    let hasSavedCheckIn: Bool
    let onQuickCheckIn: () -> Void

    @State var activeSheet: DashboardSheet?
    @State var lowEnergyQuestionAnswered = false
    @EnvironmentObject var trialController: CoachingTrialController

    enum DashboardSheet: String, Identifiable {
        case insights
        case coach
        case wellness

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
                    if shouldAskLowEnergyQuestion {
                        lowEnergyQuestion
                    }
                    wellnessQuickActions
                    RecoveryReminderActionsSection(presentation: recoveryActions)
                    WeeklyReviewSection(
                        snapshots: snapshots,
                        plans: activityPlans,
                        planChanges: planChanges,
                        matches: activityMatches,
                        starterWeek: starterWeek
                    ) { selectedTab = 3 }
                    if !todayPlans.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Today's plan").font(.headline)
                            ForEach(todayPlans) { plan in
                                todayPlanText(plan)
                            }
                            Button("View plan") { selectedTab = 3 }
                                .accessibilityIdentifier(AccessibilityID.todayOpenPlan)
                        }
                        .padding()
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                    }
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
                    CoachingTrialPanel(
                        controller: trialController,
                        findings: findings,
                        weekdayOverride: scenario == .midweekPattern ? 4 : nil
                    )
                    DashboardScoreView(scores: scores, showsSampleData: scenario != .empty) {
                        activeSheet = .insights
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .sheet(item: $activeSheet, content: sheetContent)
            .task { await wellnessStore.refresh() }
        }
    }
}

extension PlannedActivityKind {
    var dashboardTitle: String {
        switch self {
        case .gym: "Gym"
        case .conditioning: "Conditioning"
        case .walk: "Walk"
        case .standingBreak: "Standing break"
        case .minimumViableSession: "Minimum Viable Session"
        case .custom: "Custom commitment"
        }
    }
}
