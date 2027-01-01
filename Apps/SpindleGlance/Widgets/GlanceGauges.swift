import SpindleDomain
import SwiftUI
import WidgetKit

/// Round widgets for the Lock Screen and watch faces.
struct GoalsGauge: View {
    let day: TodayGlance?

    private var inUse: Double {
        Double(max(1, day?.goalsInUse ?? 5))
    }

    var body: some View {
        Gauge(value: Double(day?.goalsMet ?? 0), in: 0 ... inUse) {
            Text("Goals")
        } currentValueLabel: {
            Text("\(day?.goalsMet ?? 0)/\(Int(inUse))")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .accessibilityLabel(day?.goalText ?? "Open Spindle")
    }
}

struct WaterGauge: View {
    let water: TodayGlance.Water?

    var body: some View {
        Gauge(value: water?.progress ?? 0) {
            Image(systemName: "waterbottle")
        } currentValueLabel: {
            Image(systemName: "waterbottle")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .accessibilityLabel(water?.leftText ?? "Water")
    }
}
