import BioCoachAnalytics
import SwiftUI

extension FitNotesTrainView {
    var weeklyCard: some View {
        let completed = motivation.weeklyWorkoutsCompleted
        let target = motivation.weeklyWorkoutsTarget
        return Button(action: onOpenMilestones) {
            BioSurfaceCard {
                HStack {
                    Text("This week").font(.headline)
                    Spacer()
                    Text("\(completed) / \(target) workouts")
                        .font(.subheadline.weight(.semibold))
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                }
                ProgressView(value: Double(min(completed, target)), total: Double(target))
                    .tint(BioColor.strength)
                ViewThatFits(in: .horizontal) {
                    HStack { streakBadge; Spacer(); scoreBadge }
                    VStack(alignment: .leading) { streakBadge; scoreBadge }
                }
                .font(.caption.weight(.medium))
            }
            .monospacedDigit()
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Progress and Awards")
    }

    private var streakBadge: some View {
        let weeks = motivation.trainingStreakWeeks
        let label = motivation.isStreakProtected ? "Streak protected · \(weeks) wk" : "\(weeks)-week streak"
        return Label(
            weeks > 0 ? label : "Milestones",
            systemImage: motivation.isStreakProtected ? "shield.fill" : "trophy.fill"
        )
        .foregroundStyle(.secondary)
    }

    private var scoreBadge: some View {
        Text("Consistency \(motivation.scores.consistency)")
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(BioColor.strength.opacity(0.10), in: Capsule())
    }
}
