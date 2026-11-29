import ActivityKit
import SwiftUI
import WidgetKit

struct RestTimerLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestTimerActivityAttributes.self) { context in
            HStack {
                VStack(alignment: .leading) {
                    Text("Bio-Coach Rest")
                        .font(.headline)
                    Text(context.attributes.exerciseName)
                        .font(.subheadline)
                }
                Spacer()
                if let deadline = context.state.deadline {
                    Text(deadline, style: .timer)
                        .monospacedDigit()
                        .accessibilityIdentifier("biocoach.restTimer.liveActivity.deadline")
                } else {
                    Text("Ended")
                }
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("Rest")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let deadline = context.state.deadline {
                        Text(deadline, style: .timer)
                            .monospacedDigit()
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.attributes.exerciseName)
                }
            } compactLeading: {
                Text("R")
            } compactTrailing: {
                if let deadline = context.state.deadline {
                    Text(deadline, style: .timer)
                        .monospacedDigit()
                }
            } minimal: {
                Text("R")
            }
        }
    }
}
