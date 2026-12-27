import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct CalendarPlanListRow: View {
    @ObservedObject var planner: CalendarPlanner
    let plan: PlannedActivityBlock
    let availability: DateInterval
    let workouts: [WorkoutSession]
    @Binding var matches: [ActivityMatch]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            planTitle
            if let criteria = plan.customCriteria {
                Text("Criteria: \(criteria)").font(.footnote)
            }
            Text(plan.startDate, format: .dateTime)
            Text(planSubtitle).foregroundStyle(.secondary)
            overlapMessage
            customCommitmentAction
            overlapAction
            minimumSessionAction
            recoveryAction
            Button("Move +30 min") {
                Task { await planner.reschedule(plan, by: 1800) }
            }
            .accessibilityIdentifier("biocoach.customCommitment.reschedule")
            Button("Delete plan", role: .destructive) {
                Task { await planner.delete(plan) }
            }
            .accessibilityIdentifier(AccessibilityID.calendarDelete)
            .tint(planTint)
        }
        .padding(.horizontal, BioSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bioCardChrome(radius: BioRadius.card, tint: planTint)
    }

    private var planTint: Color {
        switch plan.activityKind {
        case .gym, .minimumViableSession: BioColor.strength
        case .walk, .conditioning, .standingBreak: BioColor.longevity
        case .custom: BioColor.readiness
        }
    }

    @ViewBuilder
    private var planTitle: some View {
        switch plan.activityKind {
        case .walk:
            Text(plan.activityKind.displayTitle).font(.headline)
                .accessibilityIdentifier(AccessibilityID.calendarPlannedWalk)
        case .standingBreak:
            Text(plan.activityKind.displayTitle).font(.headline)
                .accessibilityIdentifier(AccessibilityID.calendarPlannedStandingBreak)
        case .gym, .conditioning, .minimumViableSession:
            Text(plan.activityKind.displayTitle).font(.headline)
                .accessibilityIdentifier("biocoach.calendar.plannedActivity")
        case .custom:
            Text(plan.customTitle ?? "Custom commitment").font(.headline)
                .accessibilityIdentifier("biocoach.customCommitment.occurrence")
        }
    }

    private var planSubtitle: String {
        let base = "\(plan.durationMinutes) min"
        return plan.calendarEventId == nil ? "\(base) · Local" : "\(base) · Calendar event"
    }

    private var overlapMessage: some View {
        CalendarPlanOverlapMessage(
            reason: planner.overlapReasons[plan.id],
            isSkipped: planner.skippedPlanIDs.contains(plan.id)
        )
    }

    @ViewBuilder
    private var customCommitmentAction: some View {
        if plan.activityKind == .custom, plan.endDate <= Date() {
            if isConfirmed {
                Text("Confirmed")
                    .accessibilityIdentifier("biocoach.customCommitment.confirmed")
            } else {
                Button("Confirm complete", action: confirm)
                    .accessibilityIdentifier("biocoach.customCommitment.confirm")
            }
        }
    }

    @ViewBuilder
    private var overlapAction: some View {
        if planner.overlappingPlanIDs.contains(plan.id) {
            Button("Find an alternative in this window") {
                Task { await planner.findAlternative(for: plan, in: availability) }
            }
            .accessibilityIdentifier(AccessibilityID.calendarOverlapAlternative)
        }
    }

    @ViewBuilder
    private var minimumSessionAction: some View {
        if plan.activityKind == .gym {
            Button("Convert to 15-min MVS") {
                Task { await planner.convertToMVS(plan) }
            }
        }
    }

    @ViewBuilder
    private var recoveryAction: some View {
        let alternatives = planner.recoveryAlternatives(
            for: plan,
            availability: availability,
            workouts: workouts
        )
        if !isConfirmed, !alternatives.isEmpty {
            Menu {
                ForEach(alternatives) { alternative in
                    recoveryChoiceButton(alternative)
                }
            } label: {
                Text("Recover missed session")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier(AccessibilityID.calendarRecovery)
        }
    }

    private var isConfirmed: Bool {
        matches.contains { match in
            guard case let .matched(planID) = match.outcome else { return false }
            return planID == plan.id
        }
    }

    private func confirm() {
        guard !isConfirmed else { return }
        matches.append(ActivityMatch(
            id: plan.id,
            activityID: plan.id,
            source: .manualEntry,
            outcome: .matched(planID: plan.id)
        ))
    }

    @ViewBuilder
    private func recoveryChoiceButton(_ alternative: MissedSessionAlternative) -> some View {
        let action: () -> Void = { Task { await planner.applyRecovery(plan, alternative: alternative) } }
        switch alternative.kind {
        case .shorter:
            Button(recoveryTitle(alternative), action: action)
                .accessibilityIdentifier(AccessibilityID.calendarRecoveryShorter)
        case .later:
            Button(recoveryTitle(alternative), action: action)
                .accessibilityIdentifier(AccessibilityID.calendarRecoveryLater)
        case .rest:
            Button(recoveryTitle(alternative), action: action)
                .accessibilityIdentifier(AccessibilityID.calendarRecoveryRest)
        }
    }

    private func recoveryTitle(_ alternative: MissedSessionAlternative) -> String {
        let time = alternative.startDate?.formatted(date: .abbreviated, time: .shortened) ?? ""
        return switch alternative.kind {
        case .shorter:
            "Move as 15-min MVS · \(time)"
        case .later:
            "Move later · \(time)"
        case .rest:
            "Rest today"
        }
    }
}

private extension PlannedActivityKind {
    var displayTitle: String {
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
