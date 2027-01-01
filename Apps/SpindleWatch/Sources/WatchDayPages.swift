import SpindleDomain
import SwiftUI

/// The next thing the Watch can finish, large. What needs the iPhone is only named.
struct NextPage: View {
    let day: TodayGlance?
    let date: Date
    let finish: (TodayGlance.Step) -> Void
    let startTraining: () -> Void

    private var steps: [TodayGlance.Step] {
        day?.steps(at: date) ?? []
    }

    private var next: TodayGlance.Step? {
        steps.first(where: \.isDoneOnWatch) ?? steps.first
    }

    private var others: [String] {
        steps.filter { $0.id != next?.id }.map(\.title)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(day?.headline(at: date) ?? "Open Spindle on your iPhone once")
                .font(.footnote)
                .foregroundStyle(SpindleColor.inkMuted)
                .accessibilityIdentifier("spindle.watch.headline")
            if let next {
                Text(next.title)
                    .font(SpindleType.display(.title2))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if !others.isEmpty {
                    Text("Then \(others.formatted(.list(type: .and)))")
                        .font(.footnote)
                        .foregroundStyle(SpindleColor.inkMuted)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                action(next)
            } else {
                if let day {
                    Text(day.goalText).font(SpindleType.display(.title2)).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func action(_ step: TodayGlance.Step) -> some View {
        if step.kind == .workoutOrMVS {
            Button("Start training", action: startTraining).buttonStyle(WatchPrimaryButtonStyle())
        } else if step.finishesWithTap {
            Button(step.kind == .hydrationTarget ? "Log one bottle" : "Done") { finish(step) }
                .buttonStyle(WatchPrimaryButtonStyle())
                .accessibilityLabel(step.kind == .hydrationTarget ? "Log one bottle" : "Finish \(step.title)")
                .accessibilityIdentifier("spindle.watch.finishStep")
        } else {
            Text("Log this on your iPhone.").font(.footnote)
        }
    }
}

struct GoalsPage: View {
    let day: TodayGlance?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(day?.goalText ?? "No goals yet")
                .font(SpindleType.display(.title3))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            ForEach(Array(zip(day?.goals ?? [], SpindleColor.dyes)), id: \.0.id) { goal, color in
                HStack {
                    Text(goal.pillar.title).font(.footnote.weight(.semibold))
                    Spacer()
                    SpindleThreadShape(progress: goal.progress ?? 0)
                        .fill(color)
                        .frame(width: 72, height: 9)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(goal.pillar.title), \(goal.reading)\(goal.isMet ? ", done" : "")")
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct WaterPage: View {
    let water: TodayGlance.Water?
    let log: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(water?.leftText ?? "Water")
                .font(SpindleType.display(.title2))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier("spindle.watch.waterLeft")
            if let water {
                Text(water.amountText).font(.footnote).foregroundStyle(SpindleColor.inkMuted)
                SpindleThreadShape(progress: water.progress)
                    .fill(SpindleColor.ink)
                    .frame(height: 10)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            Button("Log one bottle", action: log)
                .buttonStyle(WatchPrimaryButtonStyle())
                .disabled(water == nil)
                .accessibilityIdentifier("spindle.watch.logBottle")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private extension TodayGlance.Step {
    var isDoneOnWatch: Bool {
        finishesWithTap || kind == .workoutOrMVS
    }
}
