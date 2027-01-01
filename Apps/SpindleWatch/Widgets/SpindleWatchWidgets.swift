import SpindleDomain
import SwiftUI
import WidgetKit

@main
struct SpindleWatchWidgets: WidgetBundle {
    var body: some Widget {
        NextStepWidget()
        GoalsWidget()
        WaterWidget()
    }
}

private extension View {
    func onWatchFace(opening link: SpindleLink) -> some View {
        containerBackground(SpindleColor.ground, for: .widget).widgetURL(link.url)
    }
}

struct NextStepWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SpindleNext", provider: GlanceTimeline()) { entry in
            NextStepView(entry: entry).onWatchFace(opening: entry.steps.first?.watchLink ?? .list)
        }
        .configurationDisplayName("Next step")
        .description("The first thing left in this part of the day.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

private struct NextStepView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    private var title: String {
        entry.next.headline
    }

    private var number: Color {
        entry.next.pillar.flatMap(PillarKind.allCases.firstIndex).map { SpindleColor.dyes[$0] } ?? .primary
    }

    var body: some View {
        switch family {
        case .accessoryInline: Text(title)
        case .accessoryCorner:
            Image(systemName: "checklist")
                .font(.title3)
                .widgetLabel(title)
                .accessibilityLabel(title)
        default:
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline).lineLimit(2).widgetAccentable()
                Text(entry.next.detail, number: number).font(.footnote).foregroundStyle(.secondary)
                    .privacySensitive(entry.next.pillar != nil)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

struct GoalsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SpindleGoals", provider: GlanceTimeline()) { entry in
            GoalsView(day: entry.day).onWatchFace(opening: .today)
        }
        .configurationDisplayName("Goals")
        .description("How many of your five goals are met today.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular])
    }
}

private struct GoalsView: View {
    @Environment(\.widgetFamily) private var family
    let day: TodayGlance?

    private var inUse: Int {
        max(1, day?.goalsInUse ?? 5)
    }

    var body: some View {
        switch family {
        case .accessoryCircular: GoalsGauge(day: day)
        case .accessoryCorner:
            Text("\(day?.goalsMet ?? 0)/\(inUse)")
                .font(.title3.weight(.semibold))
                .widgetLabel {
                    Gauge(value: Double(day?.goalsMet ?? 0), in: 0 ... Double(inUse)) { Text("Goals") }
                }
                .accessibilityLabel(day?.goalText ?? "Open Spindle")
        default:
            VStack(alignment: .leading, spacing: 4) {
                Text(day?.goalText ?? "Open Spindle").font(.headline)
                HStack(spacing: 4) {
                    ForEach(Array(zip(day?.goals ?? [], SpindleColor.dyes)), id: \.0.id) { goal, color in
                        SpindleThreadShape(progress: goal.progress ?? 0)
                            .fill(color)
                            .frame(height: 9)
                            .widgetAccentable()
                    }
                }
                .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SpindleWater", provider: GlanceTimeline()) { entry in
            WaterView(water: entry.day?.water).onWatchFace(opening: .water)
        }
        .configurationDisplayName("Water")
        .description("How many bottles are left today.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline])
    }
}

private struct WaterView: View {
    @Environment(\.widgetFamily) private var family
    let water: TodayGlance.Water?

    var body: some View {
        switch family {
        case .accessoryInline: Label(water?.leftText ?? "Water", systemImage: "waterbottle")
        case .accessoryCorner:
            Image(systemName: "waterbottle")
                .font(.title3)
                .widgetLabel {
                    Gauge(value: water?.progress ?? 0) { Text("Water") }
                }
                .accessibilityLabel(water?.leftText ?? "Water")
        default: WaterGauge(water: water)
        }
    }
}

private extension TodayGlance.Step {
    /// Training has its own page on the Watch. Everything else starts from the next step.
    var watchLink: SpindleLink {
        kind == .workoutOrMVS ? .training : .list
    }
}
