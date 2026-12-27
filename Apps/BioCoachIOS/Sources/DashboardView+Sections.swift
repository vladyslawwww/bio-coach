import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import SwiftUI

extension DashboardView {
    var wellnessQuickActions: some View {
        BioSurfaceCard {
            HStack(spacing: BioSpacing.xs) {
                Image(systemName: "drop.fill")
                    .font(.subheadline.weight(.semibold))
                    .bioIconBadge(color: BioColor.longevity, size: 30)
                Text("Water & supplements")
                    .font(.headline)
            }
            HStack(spacing: BioSpacing.sm) {
                Button(action: logWaterAction) {
                    Label("Log water", systemImage: "drop.fill")
                }
                .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.longevity))
                .accessibilityIdentifier(AccessibilityID.wellnessWaterQuickLog)
                Button(action: logSupplementAction) {
                    Label("Supplement", systemImage: "capsule.fill")
                }
                .buttonStyle(BioSecondaryButtonStyle(accent: BioColor.physique))
                .accessibilityIdentifier(AccessibilityID.wellnessSupplementQuickLog)
            }
            Button("Edit water & supplement routines") { activeSheet = .wellness }
                .font(.subheadline)
                .accessibilityIdentifier(AccessibilityID.wellnessEditRoutines)
            if let status = wellnessStore.status {
                Text(status).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    var glanceTileGrid: some View {
        let columns = dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [
                GridItem(.flexible(), spacing: BioSpacing.sm),
                GridItem(.flexible(), spacing: BioSpacing.sm),
            ]
        return LazyVGrid(columns: columns, spacing: BioSpacing.sm) {
            Button(action: logWaterAction) {
                BioMetricTile(
                    title: "Hydration",
                    value: wellnessStore.snapshot.waterRoutine == nil ? "Not set" : "Ready",
                    subtitle: wellnessStore.snapshot.waterRoutine == nil
                        ? "Set bottle size"
                        : "Tap to log water",
                    systemImage: "drop.fill",
                    accent: BioColor.longevity
                )
            }
            .buttonStyle(.plain)
            Button(action: logSupplementAction) {
                BioMetricTile(
                    title: "Supplements",
                    value: wellnessStore.snapshot.activeSupplementSchedule == nil ? "Not set" : "Ready",
                    subtitle: wellnessStore.snapshot.activeSupplementSchedule == nil
                        ? "Add schedule"
                        : "Tap to log dose",
                    systemImage: "capsule.fill",
                    accent: BioColor.physique
                )
            }
            .buttonStyle(.plain)
            Button { selectedTab = 3 } label: {
                BioMetricTile(
                    title: "Next plan",
                    value: todayPlans.first.map(\.activityKind.dashboardTitle) ?? "Open day",
                    subtitle: todayPlans.first.map(todayPlanLabel) ?? "Schedule a block",
                    systemImage: "calendar",
                    accent: BioColor.strength
                )
            }
            .buttonStyle(.plain)
            Button { selectedTab = 1 } label: {
                BioMetricTile(
                    title: "Recovery",
                    value: recoveryActions.actions
                        .isEmpty ? "Steady" : "\(recoveryActions.actions.count) cue",
                    subtitle: recoveryActions.actions.isEmpty ? "No pending cues" : "Open recovery cue",
                    systemImage: "moon.zzz.fill",
                    accent: BioColor.readiness
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func logWaterAction() {
        if wellnessStore.snapshot.waterRoutine == nil {
            activeSheet = .wellness
        } else {
            Task { await wellnessStore.logWater(at: Date()) }
        }
    }

    private func logSupplementAction() {
        if wellnessStore.snapshot.activeSupplementSchedule == nil {
            activeSheet = .wellness
        } else {
            Task { await wellnessStore.logSupplement(at: Date()) }
        }
    }

    var shouldAskLowEnergyQuestion: Bool {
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

    var lowEnergyQuestion: some View {
        BioSurfaceCard(tint: BioColor.readiness) {
            Text("Does your energy make today's planned training feel uncertain?")
                .font(.headline)
                .accessibilityIdentifier(AccessibilityID.todayLowEnergyQuestion)
            Button("Yes, review the plan") {
                lowEnergyQuestionAnswered = true
                selectedTab = 2
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier(AccessibilityID.todayReviewTrainingPlan)
            Button("No, keep it as planned") {
                lowEnergyQuestionAnswered = true
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AccessibilityID.todayKeepTrainingPlan)
        }
    }

    func todayPlanLabel(_ plan: PlannedActivityBlock) -> String {
        let time = plan.startDate.formatted(date: .omitted, time: .shortened)
        return "\(plan.activityKind.dashboardTitle) · \(time)"
    }

    @ViewBuilder
    func todayPlanText(_ plan: PlannedActivityBlock) -> some View {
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

    var findings: [CorrelationFinding] {
        CausalityCorrelationEngine().analyzeHealthPatterns(snapshots: snapshots)
    }

    @ViewBuilder
    var actionControls: some View {
        if scenario == .error {
            Button {
                scenario = .populated
            } label: {
                Label("Retry Sync", systemImage: "arrow.clockwise")
            }
            .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.physique))
            .accessibilityIdentifier(AccessibilityID.retryButton)
        } else if hasSavedCheckIn {
            Label("Checked in today", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BioColor.longevity)
            Button(action: onQuickCheckIn) {
                Label("Edit Check-In", systemImage: "slider.horizontal.3")
            }
            .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.longevity))
            .accessibilityIdentifier(AccessibilityID.quickLogButton)
        } else {
            Button(action: onQuickCheckIn) {
                Label("Quick Check-In", systemImage: "sun.max.fill")
            }
            .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.physique))
            .accessibilityIdentifier(AccessibilityID.quickLogButton)
        }
    }
}
