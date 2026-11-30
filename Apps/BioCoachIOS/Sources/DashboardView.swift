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

    @State private var activeSheet: DashboardSheet?
    @State private var lowEnergyQuestionAnswered = false
    @EnvironmentObject private var trialController: CoachingTrialController

    private enum DashboardSheet: String, Identifiable {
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
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .insights:
                    DashboardInsightsView(
                        showsSampleData: scenario != .empty,
                        findings: findings,
                        snapshots: snapshots,
                        plans: activityPlans,
                        strengthScore: scores?.strength ?? 0
                    )
                case .coach:
                    DailyCoachView(
                        brief: OfflineDailyCoach().brief(
                            scores: scores,
                            finding: findings.first,
                            sleep: snapshots.compactMap(\.sleep).last
                        ),
                        request: scores.map {
                            CoachingBriefRequest(
                                scores: $0,
                                findings: findings,
                                gymROI: nil,
                                userGoalNote: ""
                            )
                        },
                        showsSampleData: scenario != .empty,
                        wellnessStore: wellnessStore
                    )
                case .wellness:
                    WellnessRoutineView(store: wellnessStore)
                }
            }
            .task { await wellnessStore.refresh() }
        }
    }

    private var scores: CoachPillarScores? {
        snapshots.isEmpty ? nil : PillarScoringEngine().score(window: snapshots)
    }

    private var wellnessQuickActions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Water & supplements").font(.headline)
            HStack {
                Button("Log water") {
                    if wellnessStore.snapshot.waterRoutine == nil {
                        activeSheet = .wellness
                    } else {
                        Task { await wellnessStore.logWater(at: Date()) }
                    }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.wellnessWaterQuickLog)
                Button("Log supplement") {
                    if wellnessStore.snapshot.activeSupplementSchedule == nil {
                        activeSheet = .wellness
                    } else {
                        Task { await wellnessStore.logSupplement(at: Date()) }
                    }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(AccessibilityID.wellnessSupplementQuickLog)
            }
            Button("Edit water & supplement routines") { activeSheet = .wellness }
                .accessibilityIdentifier(AccessibilityID.wellnessEditRoutines)
            if let status = wellnessStore.status {
                Text(status).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private var shouldAskLowEnergyQuestion: Bool {
        guard !lowEnergyQuestionAnswered, let plannedTraining = todayPlans.first(where: {
            $0.activityKind == .gym || $0.activityKind == .minimumViableSession
        }) else {
            return false
        }
        return snapshots.contains { snapshot in
            Calendar.current.isDate(snapshot.day, inSameDayAs: plannedTraining.startDate)
                && TrainingRecoveryFeedback.shouldAskPlanQuestion(
                    energyScore: snapshot.mood?.energyScore,
                    hasPlannedTraining: true
                )
        }
    }

    private var lowEnergyQuestion: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Does your energy make today's planned training feel uncertain?")
                .font(.headline)
                .accessibilityIdentifier(AccessibilityID.todayLowEnergyQuestion)
            Button("Yes, review the plan") {
                lowEnergyQuestionAnswered = true
                selectedTab = 2
            }
            .accessibilityIdentifier(AccessibilityID.todayReviewTrainingPlan)
            Button("No, keep it as planned") {
                lowEnergyQuestionAnswered = true
            }
            .accessibilityIdentifier(AccessibilityID.todayKeepTrainingPlan)
        }
        .padding()
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func todayPlanLabel(_ plan: PlannedActivityBlock) -> String {
        let time = plan.startDate.formatted(date: .omitted, time: .shortened)
        return "\(plan.activityKind.dashboardTitle) · \(time)"
    }

    @ViewBuilder
    private func todayPlanText(_ plan: PlannedActivityBlock) -> some View {
        switch plan.activityKind {
        case .walk:
            Text(todayPlanLabel(plan)).accessibilityIdentifier(AccessibilityID.todayPlannedWalk)
        case .standingBreak:
            Text(todayPlanLabel(plan)).accessibilityIdentifier(AccessibilityID.todayPlannedStandingBreak)
        case .gym, .conditioning, .minimumViableSession:
            Text(todayPlanLabel(plan)).accessibilityIdentifier(AccessibilityID.todayPlannedActivity)
        case .custom:
            let title = plan.customTitle ?? "Custom commitment"
            let time = plan.startDate.formatted(date: .omitted, time: .shortened)
            Text("\(title) · \(time)")
                .accessibilityIdentifier("biocoach.today.customCommitment")
        }
    }

    private var findings: [CorrelationFinding] {
        CausalityCorrelationEngine().analyzeHealthPatterns(snapshots: snapshots)
    }

    @ViewBuilder
    private var actionControls: some View {
        if scenario == .error {
            Button("Retry Sync") {
                scenario = .populated
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.retryButton)
        } else if hasSavedCheckIn {
            Text("Checked in today")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button("Edit Check-In", action: onQuickCheckIn)
                .buttonStyle(.bordered)
                .accessibilityIdentifier(AccessibilityID.quickLogButton)
        } else {
            Button("Quick Check-In", action: onQuickCheckIn)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AccessibilityID.quickLogButton)
        }
    }
}

private extension PlannedActivityKind {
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
