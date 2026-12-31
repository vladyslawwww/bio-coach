import SpindleAnalytics
import SwiftUI

/// The last seven days or weeks as a plain count. It never shows a run that can break.
struct RecentPeriodsView: View {
    let track: ProgressMilestones.Track
    let workoutDaysPerWeek: Int?

    private var unit: String {
        track.weekly ? "week" : "day"
    }

    private var period: String {
        track.weekly ? "This week" : "Today"
    }

    var body: some View {
        let streak = track.streak(workoutDaysPerWeek: workoutDaysPerWeek)
        VStack(alignment: .leading, spacing: 10) {
            Text("\(streak.recent.count { $0 }) of the last \(streak.recent.count) \(unit)s").font(.headline)
            HStack(spacing: 5) {
                ForEach(streak.recent.indices, id: \.self) { index in
                    segment(streak.recent[index], stepsBack: streak.recent.count - 1 - index)
                }
            }
            HStack {
                Text("Oldest")
                Spacer()
                Text(period)
            }
            .font(.footnote)
            .foregroundStyle(SpindlePalette.inkMuted)
            .accessibilityHidden(true)
            Text(rule(target: streak.target)).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
        }
        .foregroundStyle(SpindlePalette.ink)
        .padding(.vertical, 4)
    }

    private func segment(_ hit: Bool, stepsBack: Int) -> some View {
        Capsule()
            .fill(hit ? SpindlePalette.ink : SpindlePalette.surfaceSunken)
            .frame(height: 22)
            .overlay {
                if hit {
                    Image(systemName: "checkmark").font(.footnote.bold())
                        .foregroundStyle(SpindlePalette.canvasPrimary)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement()
            .accessibilityLabel(stepsBack == 0 ? period :
                "\(stepsBack) \(unit)\(stepsBack == 1 ? "" : "s") ago")
            .accessibilityValue(hit ? "Logged" : (stepsBack == 0 ? "Open" : "Nothing logged"))
    }

    private func rule(target: Int) -> String {
        if track.id == "training" {
            return target == 1
                ? "A week counts with 1 training day." : "A week counts with \(target) training days."
        }
        return track.weekly ? "A week counts with one check-in." : "A day counts once, however much you log."
    }
}
