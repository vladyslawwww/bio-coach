import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// How many days each kind of log has, and the last seven days or weeks.
struct ProgressMilestonesSheet: View {
    let milestones: ProgressMilestones
    let weeklyGoal: Int
    @Environment(\.dismiss) private var dismiss
    @State private var selection = "training"

    var body: some View {
        NavigationStack {
            SpindleList {
                if let track = milestones.tracks.first(where: { $0.id == selection }) {
                    showcase(track)
                    RecentPeriodsView(track: track, workoutDaysPerWeek: weeklyGoal)
                }
                weeklyGoalSection
            }
            .navigationTitle("Days logged")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.accessibilityIdentifier("awards.done") }
        }
    }

    private var weeklyGoalSection: some View {
        let days = milestones.trainingDaysThisWeek
        return Section("This week") {
            LabeledContent("Strength training", value: "\(days) of \(weeklyGoal) days")
            ProgressView(value: Double(min(days, weeklyGoal)), total: Double(weeklyGoal))
                .accessibilityLabel("Training days this week")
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
}
