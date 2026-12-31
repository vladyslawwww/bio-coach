import ActivityKit
import SwiftUI
import WidgetKit

struct RoutineActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RoutineActivityAttributes.self) { context in
            HStack(spacing: 14) {
                SpindleMark(steps: steps(context.state), color: SpindleColor.ink)
                    .frame(width: 58, height: 58)
                    .accessibilityHidden(true)
                VStack(alignment: .leading) {
                    Text("\(context.state.remaining) left").font(SpindleType.display(.title2))
                    Text(context.attributes.slot).foregroundStyle(SpindleColor.inkMuted)
                    controls(context.state)
                }
            }
            .padding()
            .foregroundStyle(SpindleColor.ink)
            .tint(SpindleColor.ink)
            .activityBackgroundTint(SpindleColor.ground)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.attributes.slot)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("\(context.state.remaining) left")
                }
                DynamicIslandExpandedRegion(.bottom) {
                    controls(context.state)
                }
            } compactLeading: {
                Image(systemName: "checklist")
            } compactTrailing: {
                Text("\(context.state.remaining)")
            } minimal: {
                Image(systemName: "checklist")
            }
            .widgetURL(TodayWidgetLink.today.url)
        }
    }

    private func steps(_ state: RoutineActivityAttributes.ContentState) -> [Double] {
        Array(repeating: 1, count: state.completed) + Array(repeating: 0, count: state.remaining)
    }

    private func controls(_ state: RoutineActivityAttributes.ContentState) -> some View {
        HStack {
            if let url = TodayWidgetLink.today.url {
                Link("Open", destination: url)
            }
            if let id = state.pendingIDs.first {
                Button(intent: RoutineWidgetActionIntent(action: "complete:\(id)")) {
                    Text("Next done")
                }
            }
            Spacer()
            Button(intent: EndRoutineActivityIntent()) { Text("Dismiss") }
        }
        .buttonStyle(.bordered)
    }
}
