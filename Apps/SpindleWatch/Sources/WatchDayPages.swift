import SpindleDomain
import SwiftUI

/// What is next, in the words the iPhone uses, and the first step the Watch can finish.
struct NextPage: View {
    @Environment(\.spindleSky) private var sky
    let day: TodayGlance?
    let date: Date
    let finish: (TodayGlance.Step) -> Void
    let startTraining: () -> Void
    let logBottle: () -> Void
    /// False while another page or screen is shown.
    let isInFront: Bool

    private var steps: [TodayGlance.Step] {
        day?.steps(at: date) ?? []
    }

    private var next: NextStep {
        day?.next(at: date) ?? NextStep(
            action: .rest, headline: "Open Spindle.", detail: "Your iPhone sends the day here.", pillar: nil
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(next.headline)
                .font(SpindleType.display(.title2))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier("spindle.watch.headline")
            Text(next.detail, number: number)
                .font(.footnote)
                .lineLimit(2)
            if let sky {
                GlanceScene(
                    action: next.action,
                    sky: sky,
                    isStill: !isInFront || day?.isCalm == true,
                    below: hasButton ? 0 : 40
                )
            } else {
                Spacer(minLength: 0)
            }
            action
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var number: Color {
        guard let pillar = next.pillar else { return SpindleColor.ink }
        return sky?.textDye(pillar.order).color ?? SpindleColor.dyes[pillar.order]
    }

    private var hasButton: Bool {
        !steps.isEmpty || [.train, .drink].contains(next.action)
    }

    @ViewBuilder private var action: some View {
        if let step = steps.first(where: \.isDoneOnWatch) {
            button(step)
        } else if !steps.isEmpty {
            Text("Log this on your iPhone.").font(.footnote)
        } else if next.action == .train {
            Button("Start training", action: startTraining).buttonStyle(WatchPrimaryButtonStyle())
        } else if next.action == .drink {
            Button("Log one bottle", action: logBottle).buttonStyle(WatchPrimaryButtonStyle())
        }
    }

    private func button(_ step: TodayGlance.Step) -> some View {
        Button(step.kind.actionTitle) {
            if step.kind == .workoutOrMVS {
                startTraining()
            } else {
                finish(step)
            }
        }
        .buttonStyle(WatchPrimaryButtonStyle())
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityIdentifier("spindle.watch.finishStep")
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
            ViewThatFits(in: .vertical) {
                rows(showReadings: true)
                rows(showReadings: false)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func rows(showReadings: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(zip(day?.goals ?? [], SpindleColor.dyes)), id: \.0.id) { goal, color in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(goal.pillar.title).font(.footnote.weight(.semibold))
                        Spacer(minLength: 6)
                        if showReadings {
                            Text(goal.reading, number: color)
                                .font(.footnote)
                                .foregroundStyle(SpindleColor.inkMuted)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    .lineLimit(1)
                    SpindleThreadShape(progress: goal.progress ?? 0).fill(color).frame(height: 5)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(goal.pillar.title), \(goal.reading)\(goal.isMet ? ", done" : "")")
            }
        }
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
                Text(water.amountText, number: SpindleColor.dyes[0])
                    .font(.footnote).foregroundStyle(SpindleColor.inkMuted)
                SpindleThreadShape(progress: water.progress)
                    .fill(SpindleColor.dyes[0])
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
