import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct CalendarPlanListSection: View {
    @ObservedObject var planner: CalendarPlanner
    let availability: DateInterval
    let workouts: [WorkoutSession]

    var body: some View {
        Section("Planned blocks") {
            if planner.plans.isEmpty {
                Text("No plans yet.").foregroundStyle(.secondary)
            }
            ForEach(planner.plans) { plan in
                VStack(alignment: .leading, spacing: 4) {
                    planTitle(plan)
                    Text(plan.startDate, format: .dateTime)
                    Text(planSubtitle(plan)).foregroundStyle(.secondary)
                    if let reason = planner.overlapReasons[plan.id] {
                        if planner.skippedPlanIDs.contains(plan.id) {
                            Text(reason)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier(AccessibilityID.calendarSkipped)
                        } else {
                            Text(reason)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier(AccessibilityID.calendarOverlap)
                        }
                    }
                }
                if planner.overlappingPlanIDs.contains(plan.id) {
                    Button("Find an alternative in this window") {
                        Task { await planner.findAlternative(for: plan, in: availability) }
                    }
                    .accessibilityIdentifier(AccessibilityID.calendarOverlapAlternative)
                }
                if plan.activityKind == .gym {
                    Button("Convert to 15-min MVS") {
                        Task { await planner.convertToMVS(plan) }
                    }
                }
                let alternatives = planner.recoveryAlternatives(
                    for: plan,
                    availability: availability,
                    workouts: workouts
                )
                if !alternatives.isEmpty {
                    Menu("Recover missed session") {
                        ForEach(alternatives) { alternative in
                            recoveryChoiceButton(alternative, for: plan)
                        }
                    }
                    .accessibilityIdentifier(AccessibilityID.calendarRecovery)
                }
                Button("Move +30 min") {
                    Task { await planner.reschedule(plan, by: 1800) }
                }
                Button("Delete plan", role: .destructive) { Task { await planner.delete(plan) } }
                    .accessibilityIdentifier(AccessibilityID.calendarDelete)
            }
            if planner.needsRepair {
                Button("Retry repair") { Task { await planner.retryRepair() } }
            } else if !planner.undoHistory.isEmpty {
                Button("Undo last change") { Task { await planner.undo() } }
                    .accessibilityIdentifier(AccessibilityID.calendarUndo)
            }
        }
        .disabled(planner.isWriting)
    }

    private func planSubtitle(_ plan: PlannedActivityBlock) -> String {
        let base = "\(plan.durationMinutes) min"
        return plan.calendarEventId == nil ? "\(base) · Local" : "\(base) · Calendar event"
    }

    @ViewBuilder
    private func planTitle(_ plan: PlannedActivityBlock) -> some View {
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

    @ViewBuilder
    private func recoveryChoiceButton(
        _ alternative: MissedSessionAlternative,
        for plan: PlannedActivityBlock
    ) -> some View {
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
}

private extension PlannedActivityKind {
    var displayTitle: String {
        switch self {
        case .gym: "Gym"
        case .conditioning: "Conditioning"
        case .walk: "Walk"
        case .standingBreak: "Standing break"
        case .minimumViableSession: "Minimum Viable Session"
        }
    }
}
