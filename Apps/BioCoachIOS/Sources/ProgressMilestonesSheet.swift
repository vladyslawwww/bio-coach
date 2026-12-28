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
                weeklyGoalSection
                milestonesSection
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

    private var weeklyGoalSection: some View {
        Section("This Week") {
            weeklyGoalSummary
            Picker("Weekly goal", selection: $workoutDays) {
                Text("Off").tag(0)
                ForEach(1 ... 7, id: \.self) { Text("\($0) days").tag($0) }
            }
            if workoutDays != (goals.current.workoutDaysPerWeek ?? 0) {
                Button("Save Weekly Goal", action: saveWeeklyGoal)
            }
            if let status = goals.status {
                Text(status).foregroundStyle(.secondary)
            }
        }
    }

    private var weeklyGoalSummary: some View {
        let days = milestones.trainingDaysThisWeek
        return Group {
            if let target = goals.current.workoutDaysPerWeek {
                LabeledContent("Strength training", value: "\(days) / \(target) days")
                ProgressView(value: Double(min(days, target)), total: Double(target))
                    .accessibilityLabel("Training days this week")
            } else {
                LabeledContent("Strength training", value: "\(days) days")
            }
        }
    }

    private var milestonesSection: some View {
        Section("Milestones") {
            ForEach(milestones.tracks) { track in
                milestoneRow(track)
            }
        }
    }

    private func milestoneRow(_ track: ProgressMilestones.Track) -> some View {
        VStack(alignment: .leading, spacing: BioSpacing.xs) {
            LabeledContent(track.title, value: "\(track.count)")
                .font(.subheadline.weight(.semibold))
            if !track.earned.isEmpty {
                let earned = track.earned.map(String.init)
                Label(earned.joined(separator: " · "), systemImage: "trophy.fill")
                    .foregroundStyle(BioColor.consistency)
                    .accessibilityLabel("Earned milestones: \(earned.joined(separator: ", "))")
            }
            if let next = track.next {
                ProgressView(value: Double(track.count), total: Double(next)) {
                    Text("Next at \(next) days")
                }
                .font(.caption)
            }
        }
    }

    private func saveWeeklyGoal() {
        let before = goals.current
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
