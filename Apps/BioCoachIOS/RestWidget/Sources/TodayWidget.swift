import SwiftUI
import WidgetKit

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TodayWidgetSnapshot.widgetKind, provider: TodayWidgetProvider()) { entry in
            TodayWidgetView(action: entry.action, summary: entry.summary)
                .containerBackground(SpindleColor.ground, for: .widget)
        }
        .configurationDisplayName("Today")
        .description("What is next, and how many goals are met today.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline,
            .accessoryCircular,
        ])
    }
}

private struct TodayWidgetEntry: TimelineEntry {
    let date: Date
    let action: TodayWidgetLink
    var summary: TodayWidgetSnapshot.Summary?
}

private struct TodayWidgetProvider: TimelineProvider {
    /// What the widget picker shows. iOS never shows it as the user's own day.
    private static let sample = TodayWidgetSnapshot.Summary(
        steps: [.init(id: "sample", title: "Start training")],
        pillarStatuses: [true, true, false, true, false],
        streakWeeks: 0
    )

    func placeholder(in _: Context) -> TodayWidgetEntry {
        TodayWidgetEntry(date: .now, action: .checkIn)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayWidgetEntry) -> Void) {
        if context.isPreview {
            completion(TodayWidgetEntry(date: .now, action: .training, summary: Self.sample))
        } else {
            completion(entry(at: .now, calendar: .current))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayWidgetEntry>) -> Void) {
        let now = Date.now
        let calendar = Calendar.current
        let current = entry(at: now, calendar: calendar)
        if let nextDay = calendar.dateInterval(of: .day, for: now)?.end {
            let next = TodayWidgetEntry(date: nextDay, action: .checkIn)
            completion(Timeline(entries: [current, next], policy: .atEnd))
        } else {
            completion(Timeline(entries: [current], policy: .never))
        }
    }

    private func entry(at date: Date, calendar: Calendar) -> TodayWidgetEntry {
        let snapshot = TodayWidgetSnapshot.load(from: TodayWidgetSnapshot.sharedFile)
        let action = TodayWidgetSnapshot.action(for: date, calendar: calendar, snapshot: snapshot)
        return TodayWidgetEntry(
            date: date, action: action, summary: snapshot?.summary(for: date, calendar: calendar)
        )
    }
}

private struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let action: TodayWidgetLink
    let summary: TodayWidgetSnapshot.Summary?

    var body: some View {
        switch family {
        case .accessoryInline:
            Text(summary?.steps.first?.title ?? "Open today")
                .widgetURL(TodayWidgetLink.today.url)
        case .accessoryCircular:
            Button(intent: RoutineWidgetActionIntent(action: "water")) {
                Image(systemName: "waterbottle")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Log one bottle of water")
        case .accessoryRectangular:
            HStack(spacing: 8) {
                mark
                VStack(alignment: .leading) {
                    Text(nextTitle).font(.headline).lineLimit(2)
                    if let step = summary?.steps.first {
                        Button(intent: RoutineWidgetActionIntent(action: "complete:\(step.id)")) {
                            Text("Mark done")
                        }
                        .buttonStyle(.plain)
                        .underline()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("biocoach.widget.today")
            .widgetURL(TodayWidgetLink.today.url)
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                mark
                Text(nextTitle).font(SpindleType.display(.title3)).lineLimit(2).minimumScaleFactor(0.8)
                if let summary {
                    Text(goalText(summary)).font(.footnote).foregroundStyle(SpindleColor.inkMuted)
                }
            }
            .foregroundStyle(SpindleColor.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(action.url)
        default:
            HStack(spacing: 16) {
                mark
                VStack(alignment: .leading, spacing: 8) {
                    Text(nextTitle).font(SpindleType.display(.title2)).lineLimit(2).minimumScaleFactor(0.8)
                    if let summary {
                        Text(goalText(summary)).font(.subheadline).foregroundStyle(SpindleColor.inkMuted)
                        routineControls(summary)
                    } else {
                        actionLink(.checkIn)
                        actionLink(.training)
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(SpindleColor.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(action.url)
        }
    }

    private var nextTitle: String {
        guard let summary else { return "Open today" }
        return summary.steps.first?.title ?? "Nothing left now"
    }

    private var mark: some View {
        // Before anything is logged the logo stands in, because five empty threads read as a fault.
        (summary.map { SpindleMark(progress: $0.pillarStatuses.map { $0 ? 1 : 0 }) } ?? .logo)
            .frame(maxWidth: 88, maxHeight: 88)
            .widgetAccentable()
            .accessibilityHidden(true)
    }

    private func goalText(_ summary: TodayWidgetSnapshot.Summary) -> String {
        "\(summary.pillarStatuses.count { $0 }) of \(summary.pillarStatuses.count) goals met"
    }

    private func routineControls(_ summary: TodayWidgetSnapshot.Summary) -> some View {
        HStack {
            if let step = summary.steps.first {
                Button(intent: RoutineWidgetActionIntent(action: "complete:\(step.id)")) { Text("Done") }
            }
            Button(intent: RoutineWidgetActionIntent(action: "water")) { Text("+1 bottle") }
        }
        .buttonStyle(.bordered)
        .tint(SpindleColor.ink)
    }

    @ViewBuilder
    private func actionLink(_ route: TodayWidgetLink) -> some View {
        if let url = route.url {
            Link(destination: url) { actionLabel(route) }
        }
    }

    @ViewBuilder
    private func actionLabel(_ route: TodayWidgetLink) -> some View {
        switch route {
        case .checkIn:
            Text("Check in").underline()
                .accessibilityIdentifier("biocoach.widget.checkIn")
        case .training:
            Text("Start training").underline()
                .accessibilityIdentifier("biocoach.widget.training")
        case .today:
            Text("Open today").underline()
                .accessibilityIdentifier("biocoach.widget.today")
        }
    }
}
