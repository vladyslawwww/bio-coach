import AppIntents
import SpindleDomain
import SwiftUI
import WidgetKit

struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SpindleWater", provider: GlanceTimeline()) { entry in
            WaterWidgetView(water: entry.day?.water)
                .containerBackground(SpindleColor.ground, for: .widget)
        }
        .configurationDisplayName("Water")
        .description("How much is left today. Tap to log one bottle.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

private struct WaterWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let water: TodayGlance.Water?

    var body: some View {
        if family == .accessoryCircular {
            Button(intent: LogBottleIntent()) {
                Gauge(value: water?.progress ?? 0) {
                    Image(systemName: "waterbottle")
                } currentValueLabel: {
                    Image(systemName: "waterbottle")
                }
                .gaugeStyle(.accessoryCircularCapacity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Log one bottle of water")
            .accessibilityValue(water?.leftText ?? "")
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(water?.leftText ?? "Water")
                    .font(SpindleType.display(.title3))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if let water {
                    Text(water.amountText).font(.footnote).foregroundStyle(SpindleColor.inkMuted)
                    Spacer(minLength: 0)
                    SpindleThreadShape(progress: water.progress)
                        .fill(SpindleColor.ink)
                        .frame(height: 10)
                        .widgetAccentable()
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 0)
                WaterButton()
            }
            .foregroundStyle(SpindleColor.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(SpindleLink.water.url)
        }
    }
}

struct WaterControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "SpindleWaterControl") {
            ControlWidgetButton(action: LogBottleIntent()) {
                Label("Log one bottle", systemImage: "waterbottle")
            }
        }
        .displayName("Log Water")
    }
}

struct TrainingControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "SpindleTrainingControl") {
            ControlWidgetButton(action: OpenTrainingIntent()) {
                Label("Start training", systemImage: "dumbbell")
            }
        }
        .displayName("Start Training")
    }
}

struct CoachControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "SpindleCoachControl") {
            ControlWidgetButton(action: OpenCoachIntent()) {
                Label("Ask Coach", systemImage: "bubble.left.and.text.bubble.right")
            }
        }
        .displayName("Ask Coach")
    }
}
