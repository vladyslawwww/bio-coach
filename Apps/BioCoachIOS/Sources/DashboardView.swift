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
    @State var weeklyReviewExpanded = false
    @State var coachingExpanded = false
    @State var planChangesExpanded = false
    @AppStorage(SensorySafePreference.storageKey) var sensorySafeMode = false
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
                VStack(alignment: .leading, spacing: BioSpacing.lg) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Good to see you")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text("Today")
                                .font(.largeTitle.bold())
                        }
                        Spacer()
                        Toggle(isOn: $sensorySafeMode) {
                            Image(systemName: sensorySafeMode ? "leaf.fill" : "leaf")
                                .foregroundStyle(BioColor.longevity)
                        }
                        .toggleStyle(.button)
                        .buttonBorderShape(.circle)
                        .accessibilityLabel("Sensory Safe Mode")
                        .accessibilityIdentifier("biocoach.settings.sensorySafeMode")
                    }
                    .accessibilityIdentifier(AccessibilityID.rootTitle)
                    if let banner = scenario.bannerMessage {
                        BioStatusBanner(
                            message: banner,
                            systemImage: "info.circle.fill",
                            accent: BioColor.strength
                        )
                        .accessibilityIdentifier(AccessibilityID.statusBanner)
                    }
                    BioHeroActionCard(
                        eyebrow: hasSavedCheckIn ? "Checked in" : "Daily momentum",
                        title: hasSavedCheckIn ? "Your check-in is saved" : "Start with one small win",
                        subtitle: hasSavedCheckIn
                            ? "You can edit today’s check-in whenever you need."
                            : "A quick check-in takes less than a minute.",
                        artwork: .morningFocus
                    ) {
                        VStack(alignment: .leading, spacing: BioSpacing.sm) {
                            actionControls
                            Button {
                                selectedTab = 2
                            } label: {
                                Label("Open Minimum Viable Session", systemImage: "bolt.heart.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("biocoach.today.minimumViableSession")
                        }
                    }
                    if shouldAskLowEnergyQuestion {
                        lowEnergyQuestion
                    }
                    RecoveryReminderActionsSection(presentation: recoveryActions)
                    DashboardScoreView(scores: scores, showsSampleData: scenario != .empty) {
                        activeSheet = .insights
                    }
                    glanceTileGrid
                    BioDisclosureCard(
                        title: "Weekly review",
                        subtitle: "Patterns and the next useful adjustment",
                        systemImage: "calendar.badge.clock",
                        accent: BioColor.strength,
                        isExpanded: $weeklyReviewExpanded
                    ) {
                        WeeklyReviewSection(
                            snapshots: snapshots,
                            plans: activityPlans,
                            planChanges: planChanges,
                            matches: activityMatches,
                            starterWeek: starterWeek
                        ) { selectedTab = 3 }
                    }
                    if !todayPlans.isEmpty {
                        VStack(alignment: .leading, spacing: BioSpacing.sm) {
                            Text("Today's plan").font(.headline)
                            ForEach(todayPlans) { plan in
                                todayPlanText(plan)
                            }
                            Button("View plan") { selectedTab = 3 }
                                .accessibilityIdentifier(AccessibilityID.todayOpenPlan)
                        }
                    }
                    if !planChanges.isEmpty {
                        BioDisclosureCard(
                            title: "Plan changes",
                            subtitle: "Review what changed and undo if needed",
                            systemImage: "arrow.uturn.backward",
                            accent: BioColor.consistency,
                            isExpanded: $planChangesExpanded
                        ) {
                            ActivityPlanChangeSummary(
                                changes: planChanges,
                                canUndoLatest: canUndoPlanChange,
                                onUndo: onUndoPlanChange
                            )
                        }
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
                    BioDisclosureCard(
                        title: "Coaching trial",
                        subtitle: "Try a focused prompt without clutter",
                        systemImage: "sparkles",
                        accent: BioColor.readiness,
                        isExpanded: $coachingExpanded
                    ) {
                        CoachingTrialPanel(
                            controller: trialController,
                            findings: findings,
                            weekdayOverride: scenario == .midweekPattern ? 4 : nil
                        )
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
