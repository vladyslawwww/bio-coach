import SwiftUI
import WidgetKit

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BioCoachToday", provider: TodayWidgetProvider()) { _ in
            TodayWidgetView()
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("BioCoach Today")
        .description("Open your daily check-in or strength training.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

private struct TodayWidgetEntry: TimelineEntry {
    let date: Date
}

private struct TodayWidgetProvider: TimelineProvider {
    func placeholder(in _: Context) -> TodayWidgetEntry {
        TodayWidgetEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayWidgetEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayWidgetEntry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

private struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family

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
                Text("Today")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if
                    family == .systemMedium,
                    let checkInURL = TodayWidgetLink.checkIn.url,
                    let trainingURL = TodayWidgetLink.training.url
                {
                    Link(destination: checkInURL) { checkInLabel }
                    Link(destination: trainingURL) {
                        Label("Strength Training", systemImage: "dumbbell")
                    }
                    .accessibilityIdentifier("biocoach.widget.training")
                } else {
                    checkInLabel
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(TodayWidgetLink.checkIn.url)
        }
    }

    private var checkInLabel: some View {
        Label("Daily Check-In", systemImage: "checkmark.circle")
            .font(.headline)
            .accessibilityIdentifier("biocoach.widget.checkIn")
    }
}
