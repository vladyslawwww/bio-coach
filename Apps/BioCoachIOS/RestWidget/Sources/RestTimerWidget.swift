import ActivityKit
import SwiftUI
import WidgetKit

@main
struct BioCoachWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        RestTimerWidget()
        RoutineActivityWidget()
    }
}

struct RestTimerWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivity.self) { context in
            HStack {
                VStack(alignment: .leading) {
                    Text("Rest").foregroundStyle(SpindleColor.inkMuted)
                    Text(timerInterval: Date.now ... max(Date.now, context.state.deadline), countsDown: true)
                        .font(SpindleType.display(.largeTitle))
                        .monospacedDigit()
                }
                Spacer()
                Button(intent: EndRestActivityIntent()) { Text("End") }
                    .buttonStyle(.bordered)
            }
            .padding()
            .foregroundStyle(SpindleColor.ink)
            .tint(SpindleColor.ink)
            .activityBackgroundTint(SpindleColor.ground)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    Text(timerInterval: Date.now ... max(Date.now, context.state.deadline), countsDown: true)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Button(intent: EndRestActivityIntent()) { Text("End") }
                }
            } compactLeading: {
                Image(systemName: "timer")
            } compactTrailing: {
                Text(timerInterval: Date.now ... max(Date.now, context.state.deadline), countsDown: true)
                    .monospacedDigit()
            } minimal: {
                Image(systemName: "timer")
            }
        }
    }
}
