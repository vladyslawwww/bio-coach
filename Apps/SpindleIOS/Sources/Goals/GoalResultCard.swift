import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// The change someone wants: what, how far, how fast, and when it is likely.
struct GoalResultCard: View {
    @Binding var draft: GoalDraft
    let now: Date
    let calendar: Calendar
    let weighIn: (() -> Void)?

    private var accent: Color {
        SpindlePalette.food
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.md) {
            Text("The result you want").font(.headline).accessibilityAddTraits(.isHeader)
            if draft.body == nil {
                Text("Weigh in once, and you can set a result here.").foregroundStyle(SpindlePalette.inkMuted)
                if let weighIn {
                    Button("Weigh in", action: weighIn).buttonStyle(SpindleSecondaryButtonStyle())
                }
            } else {
                measurePicker
                if let result = draft.result, let current = draft.current {
                    details(result, current: current)
                }
            }
        }
        .padding(SpindleSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .spindleCardChrome()
    }

    private var measurePicker: some View {
        Picker("Result", selection: Binding(get: { draft.result?.measure }, set: { draft.choose($0) })) {
            Text("None").tag(nil as BodyGoal.Measure?)
            ForEach(BodyGoal.Measure.allCases, id: \.self) { measure in
                if draft.body?.value(measure) != nil {
                    Text(measure.title).tag(measure as BodyGoal.Measure?)
                }
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier(AccessibilityID.goalMeasure)
    }

    @ViewBuilder
    private func details(_ result: BodyGoal, current: Double) -> some View {
        headline(result, current: current)
            .font(SpindleType.display(.title))
            .fixedSize(horizontal: false, vertical: true)
        Stepper(
            "Target \(result.measure.text(result.target))",
            onIncrement: { draft.stepTarget(up: true) },
            onDecrement: { draft.stepTarget(up: false) }
        )
        .accessibilityValue(result.measure.text(result.target))
        .accessibilityIdentifier(AccessibilityID.goalTarget)
        if let fastest = draft.fastest, fastest.pace > GoalPlan.paceStep {
            Slider(
                value: Binding(get: { result.pacePerWeek }, set: { draft.setPace($0) }),
                in: GoalPlan.paceStep ... fastest.pace,
                step: GoalPlan.paceStep
            ) {
                Text("Pace")
            } minimumValueLabel: {
                Text("Slower").font(.footnote)
            } maximumValueLabel: {
                Text("Faster").font(.footnote)
            }
            .tint(accent)
            .accessibilityValue("\(result.measure.text(result.pacePerWeek)) a week")
            .accessibilityIdentifier(AccessibilityID.goalPace)
        }
        Text(comment(result, current: current)).font(.subheadline)
        if let dates = GoalPlan.expectedDates(for: result, from: current, now: now, calendar: calendar) {
            Text("""
            \(result.measure.text(result.target)), likely between \
            \(Text(day(dates.lowerBound)).foregroundStyle(accent).fontWeight(.semibold)) and \
            \(Text(day(dates.upperBound)).foregroundStyle(accent).fontWeight(.semibold)).
            """)
            .font(.subheadline)
        }
        if result.target < current {
            Text("Under 18, pregnant, or have had an eating disorder? Talk to a doctor before losing weight.")
                .font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
        }
    }

    private func headline(_ result: BodyGoal, current: Double) -> Text {
        func colored(_ value: Double) -> Text {
            Text(result.measure.text(value)).foregroundStyle(accent)
        }
        if result.pacePerWeek == 0 {
            return Text("Hold \(colored(result.target)).")
        }
        if result.hasArrived(at: current) {
            return Text("You reached \(colored(result.target)).")
        }
        return Text("\(result.changePerWeek < 0 ? "Lose" : "Gain") \(colored(result.pacePerWeek)) a week.")
    }

    private func comment(_ result: BodyGoal, current: Double) -> String {
        if result.pacePerWeek == 0 {
            if
                let lowest = draft.body.flatMap({ GoalPlan.lowestTarget(result.measure, body: $0) }),
                current <= lowest
            {
                return "Your weight is at the low end for your height, so losing is not on offer."
            }
            return "No end date, because there is nothing to reach. Move the target to change that."
        }
        if result.hasArrived(at: current) {
            return "Pick the next target, or hold it here."
        }
        if let fastest = draft.fastest, result.pacePerWeek >= fastest.pace - 0.001 {
            return fastest.limit.reason
        }
        if let body = draft.body, GoalPlan.lowestTarget(result.measure, body: body) == result.target {
            return "The target stops here. Lower is underweight for your height."
        }
        return result.changePerWeek < 0
            ? "Reasonable. Slow enough to keep your muscle."
            : "Reasonable. Slow enough to be mostly muscle if you train."
    }

    private func day(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
            .day().month(.wide)
            .year(calendar.isDate(date, equalTo: now, toGranularity: .year) ? .omitted : .defaultDigits))
    }
}
