import BioCoachAnalytics
import SwiftUI

struct ProgressStreakView: View {
    let track: ProgressMilestones.Track
    let workoutDaysPerWeek: Int?

    var body: some View {
        let streak = track.streak(workoutDaysPerWeek: workoutDaysPerWeek)
        let unit = track.weekly ? "week" : "day"
        let period = track.weekly ? "This week" : "Today"
        return VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    streakTitle(streak, unit: unit, tint: track.emblem.tint)
                    Spacer()
                    if streak.best > 0 {
                        Text("Best \(streak.best)").font(.subheadline.monospacedDigit())
                    }
                }
                VStack(alignment: .leading) {
                    streakTitle(streak, unit: unit, tint: track.emblem.tint)
                    if streak.best > 0 {
                        Text("Best \(streak.best)")
                    }
                }
            }
            HStack(spacing: 5) {
                ForEach(streak.recent.indices, id: \.self) { index in
                    let hit = streak.recent[index]
                    Capsule()
                        .fill(hit ? track.emblem.tint.gradient : Color.secondary.opacity(0.18).gradient)
                        .frame(height: 12)
                        .overlay {
                            if hit {
                                Image(systemName: "checkmark").font(.caption2.bold()).foregroundStyle(.black)
                            }
                        }
                        .accessibilityElement()
                        .accessibilityLabel(index == 6 ? period :
                            "\(6 - index) \(unit)\(index == 5 ? "" : "s") ago")
                        .accessibilityValue(hit ? "Complete" : (index == 6 ? "Open" : "No credit"))
                }
            }
            HStack {
                Text("Last 7 \(unit)s")
                Spacer()
                Text(period)
            }.font(.caption).foregroundStyle(.secondary)
            Text(streakDescription(track, streak: streak)).font(.footnote)
        }
        .padding(.vertical, 4)
    }

    private func streakTitle(_ streak: ProgressMilestones.Streak, unit: String, tint: Color) -> some View {
        let title = streak.current > 0 ? "\(streak.current)-\(unit) streak" : "Start a new streak"
        return Label {
            Text(title).font(.headline)
        } icon: {
            Image(systemName: streak.isProtected ? "shield.fill" : "flame.fill").foregroundStyle(tint)
        }
    }

    private func streakDescription(
        _ track: ProgressMilestones.Track,
        streak: ProgressMilestones.Streak
    ) -> String {
        let unit = track.weekly ? "week" : "day"
        let grace = streak.isProtected ? "Your streak is protected." : "One missed \(unit) is covered."
        if track.id == "training" {
            let days = streak.target == 1 ? "1 training day" : "\(streak.target) training days"
            return "Each week with \(days) counts at your current target. " + grace
        }
        return (track.weekly ? "One check-in per week counts. " : "Each logged day counts once. ") + grace
    }
}
