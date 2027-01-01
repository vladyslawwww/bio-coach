import SpindleDomain
import SwiftUI
import WidgetKit

/// One thing to do. The circle finishes it. The arrow opens where a value is entered.
struct StepRow: View {
    let step: TodayGlance.Step
    let dayID: String
    var showsDetail = true

    var body: some View {
        HStack(spacing: 10) {
            StepButton(step: step, dayID: dayID)
            VStack(alignment: .leading, spacing: 0) {
                Text(step.title).font(.subheadline.weight(.semibold)).foregroundStyle(SpindleColor.ink)
                if showsDetail {
                    Text(step.detail).font(.footnote).foregroundStyle(SpindleColor.inkMuted)
                }
            }
            .lineLimit(1)
            .accessibilityHidden(true)
            Spacer(minLength: 0)
        }
    }
}

struct StepButton: View {
    let step: TodayGlance.Step
    let dayID: String
    var size: CGFloat = 28

    var body: some View {
        if step.finishesWithTap {
            Button(intent: FinishStepIntent(step, dayID: dayID)) { icon("circle") }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    step.kind == .hydrationTarget ? "Log one bottle" : "Finish \(step.title)"
                )
        } else if let url = step.kind.link.url {
            Link(destination: url) { icon("arrow.up.right.circle") }
                .accessibilityLabel("Open \(step.title)")
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .resizable()
            .scaledToFit()
            .fontWeight(.light)
            .foregroundStyle(SpindleColor.ink)
            .frame(width: size, height: size)
            .contentShape(.rect.inset(by: -6))
    }
}

/// A goal by name, how far it is as thread, and the value it is based on.
struct GoalRow: View {
    let goal: TodayGlance.Goal
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            Text(goal.pillar.title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(SpindleColor.ink)
                .frame(width: 82, alignment: .leading)
            SpindleThreadShape(progress: goal.progress ?? 0)
                .fill(color)
                .frame(width: 48, height: 7)
                .widgetAccentable()
            Text(goal.reading)
                .font(.footnote)
                .foregroundStyle(SpindleColor.inkMuted)
                .minimumScaleFactor(0.85)
                .privacySensitive()
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(goal.pillar.title), \(goal.reading)\(goal.isMet ? ", done" : "")")
    }
}

struct WaterButton: View {
    var body: some View {
        Button(intent: LogBottleIntent()) {
            Text("Log one bottle").font(.footnote.weight(.semibold)).lineLimit(1)
        }
        .buttonStyle(.bordered)
        .tint(SpindleColor.ink)
    }
}

extension TodayGlance {
    var goalText: String {
        "\(goalsMet) of \(goals.count) goals met"
    }

    var mark: SpindleMark {
        // Before anything is logged the logo stands in, because five empty threads read as a fault.
        goals.contains { $0.progress != nil } ? SpindleMark(progress: goals.map(\.progress)) : .logo
    }
}

extension TodayGlance.Water {
    var amountText: String {
        "\(loggedMillilitres.formatted()) of \(routine.dailyGoalMillilitres.formatted()) mL"
    }

    var leftText: String {
        switch bottlesLeft {
        case 0: "Water goal met"
        case 1: "One bottle left"
        default: "\(bottlesLeft) bottles left"
        }
    }
}
