import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct ProgressMilestonesSheet: View {
    let milestones: ProgressMilestones
    let goals: ProgressGoalStore
    @Environment(\.dismiss) private var dismiss
    @State private var workoutDays = 0

    var body: some View {
        NavigationStack {
            List {
                Section("This Week") {
                    let days = milestones.trainingDaysThisWeek
                    if let target = goals.current.workoutDaysPerWeek {
                        LabeledContent("Strength training", value: "\(days) / \(target) days")
                        ProgressView(value: Double(min(days, target)), total: Double(target))
                            .accessibilityLabel("Training days this week")
                    } else {
                        LabeledContent("Strength training", value: "\(days) days")
                    }
                    Picker("Weekly goal", selection: $workoutDays) {
                        Text("Off").tag(0)
                        ForEach(1 ... 7, id: \.self) { Text("\($0) days").tag($0) }
                    }
                    let before = goals.current
                    if workoutDays != (before.workoutDaysPerWeek ?? 0) {
                        Button("Save Weekly Goal") {
                            Task {
                                _ = await goals.replace(
                                    ProgressGoals(
                                        workoutDaysPerWeek: workoutDays == 0 ? nil : workoutDays,
                                        weightChangeKgPerWeek: before.weightChangeKgPerWeek
                                    ),
                                    ifCurrent: before
                                )
                            }
                        }
                    }
                    if let status = goals.status {
                        Text(status).foregroundStyle(.secondary)
                    }
                }
                Section("Milestones") {
                    ForEach(milestones.tracks) { track in
                        VStack(alignment: .leading, spacing: BioSpacing.xs) {
                            LabeledContent(track.title, value: "\(track.count)")
                                .font(.subheadline.weight(.semibold))
                            if !track.earned.isEmpty {
                                let earned = track.earned.map(String.init)
                                Label(earned.joined(separator: " · "), systemImage: "trophy.fill")
                                    .foregroundStyle(BioColor.consistency)
                                    .accessibilityLabel(
                                        "Earned milestones: \(earned.joined(separator: ", "))"
                                    )
                            }
                            if let next = track.next {
                                ProgressView(value: Double(track.count), total: Double(next)) {
                                    Text("Next at \(next) days")
                                }
                                .font(.caption)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Progress & Awards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .task {
            await goals.refresh()
            workoutDays = goals.current.workoutDaysPerWeek ?? 0
        }
    }
}
