import SwiftUI
import WidgetKit

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TodayWidgetSnapshot.widgetKind, provider: TodayWidgetProvider()) { entry in
            TodayWidgetView(action: entry.action)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("BioCoach Today")
        .description("See your next action and open daily check-in or strength training.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

private struct TodayWidgetEntry: TimelineEntry {
    let date: Date
    let action: TodayWidgetLink
}

private struct TodayWidgetProvider: TimelineProvider {
    func placeholder(in _: Context) -> TodayWidgetEntry {
        TodayWidgetEntry(date: .now, action: .checkIn)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayWidgetEntry) -> Void) {
        if context.isPreview || context.family == .accessoryRectangular {
            completion(placeholder(in: context))
        } else {
            completion(entry(at: .now, calendar: .current))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayWidgetEntry>) -> Void) {
        guard context.family != .accessoryRectangular else {
            completion(Timeline(entries: [placeholder(in: context)], policy: .never))
            return
        }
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
        return TodayWidgetEntry(date: date, action: action)
    }
}

private struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let action: TodayWidgetLink

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Text("BioCoach")
                    .font(.headline)
                Text("Open Today")
                    .font(.caption)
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
                if family == .systemMedium {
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
