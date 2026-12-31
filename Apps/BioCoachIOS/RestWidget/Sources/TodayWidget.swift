import SwiftUI
import WidgetKit

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TodayWidgetSnapshot.widgetKind, provider: TodayWidgetProvider()) { entry in
            TodayWidgetView(action: entry.action, summary: entry.summary)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("BioCoach Today")
        .description("See your next action and open daily check-in or strength training.")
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
    func placeholder(in _: Context) -> TodayWidgetEntry {
        TodayWidgetEntry(date: .now, action: .checkIn)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayWidgetEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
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
            Text(summary?.steps.first?.title ?? "BioCoach Today")
                .widgetURL(TodayWidgetLink.today.url)
        case .accessoryCircular:
            Button(intent: RoutineWidgetActionIntent(action: "water")) {
                Label("+1 Bottle", systemImage: "drop.fill").labelStyle(.iconOnly)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Log one bottle of water")
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Text("BioCoach")
                    .font(.headline)
                Text(summary?.steps.first?.title ?? "Open Today")
                    .font(.caption)
                if let step = summary?.steps.first {
                    Button(intent: RoutineWidgetActionIntent(action: "complete:\(step.id)")) {
                        Label("Complete next step", systemImage: "checkmark")
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("biocoach.widget.today")
            .widgetURL(TodayWidgetLink.today.url)
        default:
            VStack(alignment: .leading, spacing: 8) {
                if family != .systemMedium || action != .today {
                    Text("Today")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let summary {
                    Text(summary.steps.first?.title ?? "Routine caught up").font(.headline)
                    HStack {
                        Text("\(summary.pillarStatuses.count { $0 }) / 5 pillars")
                        if summary.streakWeeks > 0 {
                            Text("· \(summary.streakWeeks) wk streak")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    routineControls(summary)
                } else if family == .systemMedium || family == .systemLarge {
                    actionLink(action)
                        .font(.headline)
                    ForEach(
                        [TodayWidgetLink.checkIn, .training].filter { $0 != action },
                        id: \.self
                    ) { shortcut in
                        actionLink(shortcut)
                    }
                } else {
                    actionLabel(action)
                        .font(.headline)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(action.url)
        }
    }

    @ViewBuilder
    private func routineControls(_ summary: TodayWidgetSnapshot.Summary) -> some View {
        if let step = summary.steps.first {
            Button(intent: RoutineWidgetActionIntent(action: "complete:\(step.id)")) {
                Label("Complete", systemImage: "checkmark")
            }
            .buttonStyle(.bordered)
        }
        if family != .systemSmall {
            HStack {
                Button(intent: RoutineWidgetActionIntent(action: "water")) {
                    Label("+1 Bottle", systemImage: "drop")
                }
                Button(intent: RoutineWidgetActionIntent(action: "supplements")) {
                    Text("Take Due Stack")
                }
            }
            .buttonStyle(.bordered)
            actionLink(.training)
        }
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
            Label("Daily Check-In", systemImage: "checkmark.circle")
                .accessibilityIdentifier("biocoach.widget.checkIn")
        case .training:
            Label("Strength Training", systemImage: "dumbbell")
                .accessibilityIdentifier("biocoach.widget.training")
        case .today:
            Label("Open Today", systemImage: "gauge")
                .accessibilityIdentifier("biocoach.widget.today")
        }
    }
}
