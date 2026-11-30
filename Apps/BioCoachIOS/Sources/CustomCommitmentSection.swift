import BioCoachDomain
import SwiftUI

struct CustomCommitmentSection: View {
    @ObservedObject var planner: CalendarPlanner
    let availability: DateInterval
    @State private var title = ""
    @State private var criteria = ""
    @State private var weeklyFrequency = 1

    var body: some View {
        Section("Custom commitment") {
            TextField("Action, such as mobility", text: $title)
                .accessibilityIdentifier("biocoach.customCommitment.title")
            TextField("What counts as complete?", text: $criteria, axis: .vertical)
                .accessibilityIdentifier("biocoach.customCommitment.criteria")
            Stepper("\(weeklyFrequency) times per week", value: $weeklyFrequency, in: 1 ... 7)
                .accessibilityIdentifier("biocoach.customCommitment.frequency")
            Text("Uses the agreed availability window above, with a 30-minute slot, for four weeks.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Agree and schedule") {
                Task {
                    await planner.scheduleCustomCommitment(
                        title: title,
                        criteria: criteria,
                        weeklyFrequency: weeklyFrequency,
                        availability: availability
                    )
                }
            }
            .accessibilityIdentifier("biocoach.customCommitment.schedule")
            if
                let commitmentID = planner.plans.first(where: { $0.activityKind == .custom })?
                    .customCommitmentID
            {
                Button("Apply to future occurrences") {
                    Task {
                        await planner.updateFutureCustomCommitment(
                            id: commitmentID,
                            title: title,
                            criteria: criteria
                        )
                    }
                }
                .accessibilityIdentifier("biocoach.customCommitment.updateFuture")
                Text("Past occurrences and confirmations keep their reviewed details.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear {
            guard let custom = planner.plans.first(where: { $0.activityKind == .custom }) else { return }
            title = custom.customTitle ?? ""
            criteria = custom.customCriteria ?? ""
        }
    }
}
