import SpindleDomain
import SwiftUI
import WidgetKit

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SpindleToday", provider: GlanceTimeline()) { entry in
            TodayWidgetView(entry: entry).onSky(at: entry.date, look: entry.look)
        }
        .configurationDisplayName("Today")
        .description("What is next, and your five goals. Finish a step without opening the app.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge,
            .accessoryRectangular, .accessoryInline, .accessoryCircular,
        ])
    }
}

/// The same order as the day in the app: the words, the scene, what to do, the goals.
private struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    private var step: TodayGlance.Step? {
        entry.steps.first
    }

    var body: some View {
        switch family {
        case .accessoryInline: Text(entry.next.headline)
        case .accessoryCircular: GoalsGauge(day: entry.day)
        case .accessoryRectangular: lockScreen
        case .systemLarge: large
        default: compact
        }
    }

    private var lockScreen: some View {
        HStack(spacing: 8) {
            if let day = entry.day, let step {
                StepButton(step: step, dayID: day.dayID)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.next.headline).font(.headline).lineLimit(2)
                Text(entry.next.detail).font(.footnote).lineLimit(1).minimumScaleFactor(0.8)
                    .privacySensitive(entry.next.pillar != nil)
            }
            Spacer(minLength: 0)
        }
        .widgetURL(SpindleLink.list.url)
    }

    private var compact: some View {
        VStack(alignment: .leading, spacing: 0) {
            words
            StageView(action: entry.next.action)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL((step?.kind.link ?? (entry.next.action == .drink ? .water : .today)).url)
    }

    @ViewBuilder private var large: some View {
        if let day = entry.day {
            VStack(alignment: .leading, spacing: 10) {
                words
                StageView(action: entry.next.action, below: 0)
                // The goals share what is left.
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(zip(day.goals, SpindleColor.dyes)), id: \.0.id) { goal, color in
                        GoalRow(goal: goal, color: color).frame(maxHeight: 22)
                    }
                }
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(day.water.leftText).font(.subheadline.weight(.semibold))
                        Text(day.water.amountText, number: SpindleColor.dyes[0])
                            .font(.footnote).foregroundStyle(SpindleColor.inkMuted)
                    }
                    Spacer(minLength: 8)
                    WaterButton()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .widgetURL(SpindleLink.list.url)
        } else {
            compact
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top, spacing: 8) {
                Text(entry.next.headline)
                    .font(SpindleType.display(family == .systemSmall ? .title3 : .title2))
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let day = entry.day, let step {
                    StepButton(step: step, dayID: day.dayID, size: 32)
                }
            }
            DetailText(next: entry.next)
            if family != .systemSmall, let then = entry.thenText {
                Text(then).font(.footnote).foregroundStyle(SpindleColor.inkMuted).lineLimit(1)
            }
        }
        .foregroundStyle(SpindleColor.ink)
        .layoutPriority(1)
    }
}

private struct DetailText: View {
    @Environment(\.spindleSky) private var sky
    let next: NextStep

    var body: some View {
        Text(next.detail, number: color)
            .font(.footnote)
            .lineLimit(2)
            .minimumScaleFactor(0.85)
            .privacySensitive(next.pillar != nil)
    }

    private var color: Color {
        guard let pillar = next.pillar else { return SpindleColor.ink }
        return sky?.textDye(pillar.order).color ?? SpindleColor.dyes[pillar.order]
    }
}
