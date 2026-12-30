import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

/// Emphasized zero-shame streak & weekly goal progression card shown on the Today tab.
struct TodayStreakGoalCard: View {
    let milestones: ProgressMilestones
    let goals: ProgressGoals
    let thresholds: PillarGoalThresholds
    let onOpenMilestones: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    private var weeklyTarget: Int {
        goals.workoutDaysPerWeek ?? thresholds.weeklyWorkoutTarget
    }

    private var trainingTrack: ProgressMilestones.Track? {
        milestones.tracks.first { $0.id == "training" }
    }

    private var highlightTracks: [ProgressMilestones.Track] {
        milestones.tracks.filter { ["hydration", "supplements", "health", "nutrition"].contains($0.id) }
    }

    var body: some View {
        Button(action: onOpenMilestones) {
            BioSurfaceCard {
                headerRow
                weeklyProgressBar
                habitStreaksGrid
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.todayStreakCard)
    }

    private var headerRow: some View {
        let trainingStreak = trainingTrack?.streak(workoutDaysPerWeek: weeklyTarget)
        return HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Streaks & Weekly Goals")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(zeroShameCaption(trainingStreak))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let trainingStreak {
                HStack(spacing: 4) {
                    Image(systemName: trainingStreak.isProtected ? "shield.fill" : "flame.fill")
                        .foregroundStyle(BioColor.strength)
                    Text("\(trainingStreak.current)w")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(BioColor.strength.opacity(0.16), in: Capsule())
            }
        }
    }

    private var weeklyProgressBar: some View {
        let done = milestones.trainingDaysThisWeek
        let clamped = min(done, weeklyTarget)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Strength this week", systemImage: "dumbbell.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(done) / \(weeklyTarget) days")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.primary)
            }
            ProgressView(value: Double(clamped), total: Double(max(1, weeklyTarget)))
                .tint(BioColor.strength)
        }
    }

    private var habitStreaksGrid: some View {
        let count = typeSize.isAccessibilitySize ? 2 : 4
        let columns = Array(repeating: GridItem(.flexible(), spacing: BioSpacing.xs), count: count)
        return LazyVGrid(columns: columns, spacing: BioSpacing.xs) {
            ForEach(highlightTracks) { track in
                streakPill(track)
            }
        }
    }

    private func streakPill(_ track: ProgressMilestones.Track) -> some View {
        let streak = track.streak()
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: streak.isProtected ? "shield.fill" : track.emblem.symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(track.emblem.tint)
                Text("\(streak.current)d")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.primary)
            }
            Text(shortTrackName(track.id))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(spacing: 2) {
                ForEach(streak.recent.indices, id: \.self) { idx in
                    Circle()
                        .fill(streak.recent[idx] ? track.emblem.tint : Color.secondary.opacity(0.22))
                        .frame(width: 5, height: 5)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .bioCardChrome(radius: BioRadius.chip, sunken: true)
    }

    private func shortTrackName(_ id: String) -> String {
        switch id {
        case "hydration": "Water"
        case "supplements": "Stack"
        case "health": "Check-in"
        case "nutrition": "Food"
        default: id.capitalized
        }
    }

    private func zeroShameCaption(_ streak: ProgressMilestones.Streak?) -> String {
        guard let streak else { return "One missed period never resets your work." }
        if streak.isProtected {
            return "Grace shield active · Best \(streak.best)w"
        }
        if streak.current > 0 {
            return "1-period grace built in · Best \(streak.best)w"
        }
        return "Zero-shame streaks · Tap to inspect awards"
    }
}
