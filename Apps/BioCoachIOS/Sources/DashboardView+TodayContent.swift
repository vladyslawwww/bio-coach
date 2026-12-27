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
            DashboardScoreView(
                scores: scores,
                snapshots: snapshots,
                showsSampleData: scenario != .empty,
                onSelectPillar: { pillar in
                    selectedPillar = pillar
                    activeSheet = .insights
                },
                inspect: {
                    selectedPillar = nil
                    activeSheet = .insights
                }
            )
            glanceTileGrid
            wellnessQuickActions
            weeklyReviewDisclosure
            todaysPlanDisclosure
            planChangesDisclosure
            starterWeekAndLinks
            coachingDisclosure
        }
        .padding(.horizontal)
        .padding(.top, BioSpacing.sm)
        .padding(.bottom, 32)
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
                ? "You can edit today's check-in whenever you need."
                : "A quick check-in takes less than a minute.",
            artwork: .morningFocus
        ) {
            VStack(alignment: .leading, spacing: BioSpacing.sm) {
                actionControls
                Button {
                    selectedTab = 2
                } label: {
                    Label("Open Minimum Viable Session", systemImage: "bolt.heart.fill")
                }
                .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.strength))
                .accessibilityIdentifier("biocoach.today.minimumViableSession")
            }
        }
    }

    private var weeklyReviewDisclosure: some View {
        BioDisclosureCard(
            title: "Weekly review",
            subtitle: isWeeklyReviewAmended
                ? "Updated after late Fitatu evidence."
                : "Patterns and the next useful adjustment",
            systemImage: "calendar.badge.clock",
            accent: BioColor.strength,
            isExpanded: $weeklyReviewExpanded
        ) {
            WeeklyReviewSection(
                snapshots: snapshots,
                plans: activityPlans,
                planChanges: planChanges,
                matches: activityMatches,
                starterWeek: starterWeek,
                externalIsAmended: isWeeklyReviewAmended
            ) { selectedTab = 3 }
        }
    }

    @ViewBuilder
    private var todaysPlanDisclosure: some View {
        if !todayPlans.isEmpty {
            BioSurfaceCard(tint: BioColor.strength) {
                HStack(spacing: BioSpacing.xs) {
                    Image(systemName: "calendar")
                        .font(.subheadline.weight(.semibold))
                        .bioIconBadge(color: BioColor.strength, size: 30)
                    Text("Today's plan")
                        .font(.headline)
                }
                ForEach(todayPlans) { plan in
                    todayPlanText(plan)
                        .font(.subheadline)
                }
                Button("View plan") { selectedTab = 3 }
                    .buttonStyle(.bordered)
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
            BioSurfaceCard {
                Text("Quick navigation")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                quickNavRow(
                    title: "Strength Training",
                    systemImage: "dumbbell.fill",
                    accent: BioColor.strength
                ) { selectedTab = 2 }
                    .accessibilityIdentifier(AccessibilityID.trainingLink)
                Divider()
                quickNavRow(
                    title: "Plan an Activity",
                    systemImage: "calendar.badge.plus",
                    accent: BioColor.longevity
                ) { selectedTab = 3 }
                    .accessibilityIdentifier(AccessibilityID.calendarLink)
                Divider()
                quickNavRow(
                    title: "Daily Coach",
                    systemImage: "sparkles",
                    accent: BioColor.readiness
                ) { activeSheet = .coach }
                    .accessibilityIdentifier(AccessibilityID.coachButton)
            }
        }
    }

    private func quickNavRow(
        title: String,
        systemImage: String,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: BioSpacing.sm) {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .bioIconBadge(color: accent, size: 32)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
