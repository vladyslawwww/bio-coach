import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// How many days each kind of log has, and the last seven days or weeks.
struct ProgressMilestonesSheet: View {
    let milestones: ProgressMilestones
    let goals: ProgressGoalStore
    @Environment(\.dismiss) private var dismiss
    @State private var selection = "training"
    @State private var workoutDays = 0

    var body: some View {
        NavigationStack {
            SpindleList {
                if let track = milestones.tracks.first(where: { $0.id == selection }) {
                    showcase(track)
                    RecentPeriodsView(track: track, workoutDaysPerWeek: goals.current.workoutDaysPerWeek)
                }
                weeklyGoalSection
            }
            .navigationTitle("Days logged")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.accessibilityIdentifier("awards.done") }
        }
        .task {
            await goals.refresh()
            workoutDays = goals.current.workoutDaysPerWeek ?? 0
        }
    }

    private var weeklyGoalSection: some View {
        Section("This week") {
            weeklyGoalSummary
            Picker("Weekly goal", selection: $workoutDays) {
                Text("Off").tag(0)
                ForEach(1 ... 7, id: \.self) { Text($0 == 1 ? "1 day" : "\($0) days").tag($0) }
            }
            .accessibilityIdentifier("awards.goal")
            if workoutDays != (goals.current.workoutDaysPerWeek ?? 0) {
                Button("Save weekly goal", action: saveWeeklyGoal).accessibilityIdentifier("awards.save")
            }
            if let status = goals.status {
                Text(status).foregroundStyle(SpindlePalette.inkMuted)
            }
        }
    }

    private var weeklyGoalSummary: some View {
        let days = milestones.trainingDaysThisWeek
        return Group {
            if let target = goals.current.workoutDaysPerWeek {
                LabeledContent("Strength training", value: "\(days) of \(target) days")
                ProgressView(value: Double(min(days, target)), total: Double(target))
                    .accessibilityLabel("Training days this week")
            } else {
                LabeledContent("Strength training", value: days == 1 ? "1 day" : "\(days) days")
            }
        }
    }

    private func showcase(_ track: ProgressMilestones.Track) -> some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            Picker("Log", selection: $selection) {
                ForEach(milestones.tracks) { Text($0.title).tag($0.id) }
            }
            .accessibilityIdentifier("awards.track")
            VStack(alignment: .leading, spacing: 4) {
                Text("\(track.count)").font(SpindleType.hero).monospacedDigit()
                Text(track.count == 1 ? "day logged" : "days logged")
                Text(nextMilestone(track)).font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
            }
            .accessibilityElement(children: .combine)
        }
        .foregroundStyle(SpindlePalette.ink)
    }

    private func nextMilestone(_ track: ProgressMilestones.Track) -> String {
        guard
            let remaining = track.remainingDays,
            let next = track.next else { return "Every milestone reached" }
        return "\(remaining) more to \(next)"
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
