import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import SwiftUI

struct StarterWeekDisplay: View {
    let week: StarterWeek?
    let onOpenWorkout: () -> Void

    var body: some View {
        if let week {
            StarterWeekSection(week: week, showsAllSessions: true, onOpenWorkout: onOpenWorkout)
        }
    }
}

struct CalendarRoutinePauseProposalSection: View {
    let proposal: RoutinePauseProposal?
    let onConfirm: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        if let proposal {
            Section("Possible calendar disruption") {
                Text(proposal.reason)
                    .accessibilityIdentifier(AccessibilityID.calendarPauseProposal)
                LabeledContent(
                    "From",
                    value: proposal.startDate.formatted(date: .abbreviated, time: .omitted)
                )
                LabeledContent(
                    "Until",
                    value: proposal.endDate.formatted(date: .abbreviated, time: .omitted)
                )
                Text("Your routine stays unchanged unless you confirm this date range.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Pause routine for these dates", action: onConfirm)
                    .accessibilityIdentifier(AccessibilityID.calendarPauseConfirm)
                Button("Keep current routine", action: onDismiss)
                    .accessibilityIdentifier(AccessibilityID.calendarPauseDismiss)
            }
        }
    }
}

struct CalendarWindDownSection: View {
    let sleep: SleepRecord?
    let evidenceDay: Date?
    let planner: CalendarPlanner

    var body: some View {
        if
            let sleep, sleep.durationHours < SleepWindDownPlanner.defaultSleepGoalHours,
            let evidenceDay
        {
            Section("Recovery") {
                Button("Protect next wind-down") {
                    let targetHour = sleep.bedtimeHour24 >= 24 ? 22.5 : sleep.bedtimeHour24
                    let start = evidenceDay.addingTimeInterval(targetHour * 3600)
                    let windDown = DateInterval(start: start, duration: 1800)
                    Task { await planner.protectWindDown(sleep: sleep, during: windDown) }
                }
                .accessibilityIdentifier(AccessibilityID.protectWindDown)
                Text("One short night is a cue to protect sleep. Your prescribed workout stays planned.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct CalendarLatestChangeSection: View {
    let changes: [ActivityPlanChange]
    let canUndoLatest: Bool
    let onUndo: (ActivityPlanChange) -> Void

    var body: some View {
        if !changes.isEmpty {
            Section("Latest plan change") {
                ActivityPlanChangeSummary(
                    changes: changes,
                    canUndoLatest: canUndoLatest,
                    onUndo: onUndo
                )
            }
        }
    }
}

struct CalendarPlanOverlapMessage: View {
    let reason: String?
    let isSkipped: Bool

    var body: some View {
        if let reason {
            if isSkipped {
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
}
