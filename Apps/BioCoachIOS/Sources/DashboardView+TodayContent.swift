import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import SwiftUI

extension DashboardView {
    var dashboardContent: some View {
        VStack(alignment: .leading, spacing: BioSpacing.lg) {
            dashboardHeader
            dashboardStatusBanner
            dailyHero
            if shouldAskLowEnergyQuestion {
                lowEnergyQuestion
            }
            RecoveryReminderActionsSection(presentation: recoveryActions)
            DashboardScoreView(scores: scores, showsSampleData: scenario != .empty) {
                activeSheet = .insights
            }
            glanceTileGrid
            weeklyReviewDisclosure
            todaysPlanDisclosure
            planChangesDisclosure
            starterWeekAndLinks
            coachingDisclosure
        }
        .padding()
        .frame(maxWidth: 560, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    private var dashboardHeader: some View {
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
    }

    @ViewBuilder
    private var dashboardStatusBanner: some View {
        if let banner = scenario.bannerMessage {
            BioStatusBanner(
                message: banner,
                systemImage: "info.circle.fill",
                accent: BioColor.strength
            )
            .accessibilityIdentifier(AccessibilityID.statusBanner)
        }
    }

    private var dailyHero: some View {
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
    }

    private var weeklyReviewDisclosure: some View {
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
    }

    @ViewBuilder
    private var todaysPlanDisclosure: some View {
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
    }

    @ViewBuilder
    private var planChangesDisclosure: some View {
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
    }

    private var starterWeekAndLinks: some View {
        VStack(alignment: .leading, spacing: BioSpacing.sm) {
            if let starterWeek {
                StarterWeekSection(week: starterWeek) { selectedTab = 2 }
            }
            Button("Strength Training") { selectedTab = 2 }
                .accessibilityIdentifier(AccessibilityID.trainingLink)
            Button("Plan an Activity") { selectedTab = 3 }
                .accessibilityIdentifier(AccessibilityID.calendarLink)
            Button("Daily Coach") { activeSheet = .coach }
                .accessibilityIdentifier(AccessibilityID.coachButton)
        }
    }

    private var coachingDisclosure: some View {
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
}
