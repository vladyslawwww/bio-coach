import ActivityKit
import SwiftUI
import WidgetKit

struct RoutineActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RoutineActivityAttributes.self) { context in
            VStack(alignment: .leading) {
                Text("\(context.attributes.slot) routine").font(.headline)
                ProgressView(
                    value: Double(context.state.completed),
                    total: Double(max(1, context.state.completed + context.state.remaining))
                )
                Text("\(context.state.remaining) steps left")
                controls(context.state)
            }
            .padding()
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

    private func controls(_ state: RoutineActivityAttributes.ContentState) -> some View {
        HStack {
            if let url = TodayWidgetLink.today.url {
                Link("Open Routine", destination: url)
            }
            if let id = state.pendingIDs.first {
                Button(intent: RoutineWidgetActionIntent(action: "complete:\(id)")) {
                    Text("Complete next step")
                }
            }
            Spacer()
            Button(intent: EndRoutineActivityIntent()) { Text("Dismiss") }
        }
        .buttonStyle(.bordered)
    }
}
