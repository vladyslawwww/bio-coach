import BioCoachDomain
import SwiftUI

struct ConditioningGoalSection: View {
    let planner: CalendarPlanner
    let start: Date
    let end: Date
    @AppStorage("biocoach.calendar.conditioningApproved") private var isApproved = false
    @AppStorage("biocoach.calendar.conditioningSessionsPerWeek") private var sessionsPerWeek = 2
    @AppStorage("biocoach.calendar.conditioningDurationMinutes") private var durationMinutes = 30
    @State private var message = ""

    var body: some View {
        Section("Conditioning goal") {
            Text(
                "Cardio supports heart health and steps alongside lifting. Recreation stays on request."
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
            if isApproved {
                Text("Approved: \(sessionsPerWeek) sessions per week, \(durationMinutes) minutes each.")
                    .accessibilityIdentifier(AccessibilityID.conditioningApproved)
                Button("Schedule the next 4 weeks") {
                    Task { await schedule() }
                }
                .disabled(planner.isWriting)
                .accessibilityIdentifier(AccessibilityID.conditioningSchedule)
                Text(
                    "Uses selected hours daily. Existing plans and calendar events stay occupied."
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
                Button("Review conditioning goal") { isApproved = false }
                    .accessibilityIdentifier(AccessibilityID.conditioningReview)
            } else {
                Picker("Sessions per week", selection: $sessionsPerWeek) {
                    ForEach(1 ... 5, id: \.self) { Text("\($0)").tag($0) }
                }
                Picker("Minutes per session", selection: $durationMinutes) {
                    ForEach([20, 30, 40, 45, 60], id: \.self) { Text("\($0)").tag($0) }
                }
                Text("No recurring sessions are scheduled until you approve this goal.")
                    .font(.footnote)
                    .accessibilityIdentifier(AccessibilityID.conditioningProposal)
                Button("Approve conditioning goal") {
                    do {
                        _ = try ConditioningGoal(
                            sessionsPerWeek: sessionsPerWeek,
                            durationMinutes: durationMinutes
                        )
                        isApproved = true
                        message = "Conditioning goal approved. You can change it any time."
                    } catch {
                        message = "Choose a valid weekly goal before approving."
                    }
                }
                .accessibilityIdentifier(AccessibilityID.conditioningApprove)
            }
            if !message.isEmpty {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func schedule() async {
        do {
            let goal = try ConditioningGoal(
                sessionsPerWeek: sessionsPerWeek,
                durationMinutes: durationMinutes
            )
            try await planner.scheduleConditioning(goal: goal.approved(), starting: start, ending: end)
        } catch {
            message = "The conditioning goal could not be scheduled. Your current plans are unchanged."
        }
    }
}
