import SpindleDomain
import SwiftUI
import WidgetKit

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SpindleToday", provider: GlanceTimeline()) { entry in
            TodayWidgetView(entry: entry).containerBackground(SpindleColor.ground, for: .widget)
        }
        .configurationDisplayName("Today")
        .description("What is next, and your five goals. Finish a step without opening the app.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge,
            .accessoryRectangular, .accessoryInline, .accessoryCircular,
        ])
    }
}

private struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    private var next: TodayGlance.Step? {
        entry.steps.first
    }

    private var headline: String {
        guard let day = entry.day else { return "Open Spindle to see today" }
        if day.isPaused {
            return "Your routine is paused"
        }
        return switch entry.steps.count {
        case 0: "Nothing left \(entry.moment)"
        case 1: "One thing left \(entry.moment)"
        default: "\(entry.steps.count) left \(entry.moment)"
        }
    }

    var body: some View {
        switch family {
        case .accessoryInline: Text(next?.title ?? headline)
        case .accessoryCircular: goalsGauge
        case .accessoryRectangular: lockScreen
        case .systemSmall: small
        case .systemLarge: large
        default: medium
        }
    }

    private var goalsGauge: some View {
        Gauge(value: Double(entry.day?.goalsMet ?? 0), in: 0 ... 5) {
            Text("Goals")
        } currentValueLabel: {
            Text("\(entry.day?.goalsMet ?? 0)/5")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .accessibilityLabel(entry.day?.goalText ?? "Open Spindle")
    }

    private var lockScreen: some View {
        HStack(spacing: 8) {
            if let day = entry.day, let next {
                StepButton(step: next, dayID: day.dayID)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(next?.title ?? headline).font(.headline).lineLimit(2)
                if let day = entry.day {
                    Text(entry.steps.count > 1 ? "and \(entry.steps.count - 1) more" : day.goalText)
                        .font(.footnote)
                }
            }
            Spacer(minLength: 0)
        }
        .widgetURL(SpindleLink.list.url)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                mark(size: 46)
                Spacer()
                if let day = entry.day, let next {
                    StepButton(step: next, dayID: day.dayID, size: 34)
                }
            }
            Spacer(minLength: 0)
            Text(next?.title ?? headline)
                .font(SpindleType.display(.title3))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            if let day = entry.day {
                Text(day.goalText).font(.footnote).foregroundStyle(SpindleColor.inkMuted)
            }
        }
        .foregroundStyle(SpindleColor.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL((next?.kind.link ?? .today).url)
    }

    private var medium: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                if let day = entry.day, next != nil {
                    steps(day, limit: 3)
                } else {
                    Text(headline).font(SpindleType.display(.title2))
                        .minimumScaleFactor(0.8)
                    if entry.day == nil {
                        startLinks
                    } else {
                        WaterButton()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            VStack(spacing: 6) {
                mark(size: 76)
                if let day = entry.day {
                    Text(day.goalText).font(.footnote).foregroundStyle(SpindleColor.inkMuted)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(width: 92)
        }
        .foregroundStyle(SpindleColor.ink)
        .widgetURL(SpindleLink.list.url)
    }

    @ViewBuilder private var large: some View {
        if let day = entry.day {
            ViewThatFits(in: .vertical) {
                largeContent(day, limit: 3)
                largeContent(day, limit: 1)
            }
            .foregroundStyle(SpindleColor.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .widgetURL(SpindleLink.list.url)
        } else {
            medium
        }
    }

    private func largeContent(_ day: TodayGlance, limit: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(headline).font(SpindleType.display(.title3))
            steps(day, limit: limit)
            Divider().overlay(SpindleColor.hairline)
            // The goals share what the steps leave free.
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(zip(day.goals, SpindleColor.dyes)), id: \.0.id) { goal, color in
                    GoalRow(goal: goal, color: color).frame(maxHeight: .infinity)
                }
            }
            Divider().overlay(SpindleColor.hairline)
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(day.water.leftText).font(.subheadline.weight(.semibold))
                    Text(day.water.amountText).font(.footnote).foregroundStyle(SpindleColor.inkMuted)
                }
                Spacer(minLength: 8)
                WaterButton()
            }
        }
    }

    private func steps(_ day: TodayGlance, limit: Int) -> some View {
        ForEach(entry.steps.prefix(limit)) { StepRow(step: $0, dayID: day.dayID) }
    }

    private func mark(size: CGFloat) -> some View {
        (entry.day?.mark ?? .logo)
            .frame(width: size, height: size)
            .widgetAccentable()
            .accessibilityHidden(true)
    }

    private var startLinks: some View {
        ForEach([("Check in", SpindleLink.checkIn), ("Start training", .training)], id: \.1) { title, link in
            if let url = link.url {
                Link(destination: url) { Text(title).font(.subheadline.weight(.semibold)).underline() }
            }
        }
    }
}
