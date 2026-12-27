import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import SwiftUI

extension DashboardView {
    var glanceTileGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: BioSpacing.sm),
                GridItem(.flexible(), spacing: BioSpacing.sm),
            ],
            spacing: BioSpacing.sm
        ) {
            BioMetricTile(
                title: "Hydration",
                value: wellnessStore.snapshot.waterRoutine == nil ? "Not set" : "Routine ready",
                subtitle: "Water",
                systemImage: "drop.fill",
                accent: BioColor.longevity
            )
            BioMetricTile(
                title: "Supplements",
                value: wellnessStore.snapshot.activeSupplementSchedule == nil ? "Not set" : "Routine ready",
                subtitle: "Daily routine",
                systemImage: "capsule.fill",
                accent: BioColor.physique
            )
            BioMetricTile(
                title: "Next plan",
                value: todayPlans.first.map(\.activityKind.dashboardTitle) ?? "Open",
                subtitle: todayPlans.first.map(todayPlanLabel),
                systemImage: "calendar",
                accent: BioColor.strength
            )
            BioMetricTile(
                title: "Recovery",
                value: recoveryActions.actions.isEmpty ? "Clear" : "Reminder",
                subtitle: "Gentle nudge",
                systemImage: "moon.zzz.fill",
                accent: BioColor.readiness
            )
        }
    }

    var wellnessQuickActions: some View {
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
        .bioCardChrome()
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
        .bioCardChrome()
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
