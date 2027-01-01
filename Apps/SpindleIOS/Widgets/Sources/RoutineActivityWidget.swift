import ActivityKit
import SpindleDomain
import SwiftUI
import WidgetKit

struct RoutineActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RoutineActivity.self) { context in
            RoutineActivityView(attributes: context.attributes, state: context.state, isOver: context.isStale)
                .activityBackgroundTint(SpindleColor.ground)
                .activitySystemActionForegroundColor(SpindleColor.ink)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.state.leftText).font(SpindleType.display(.title3)).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Button(intent: HideRoutineIntent()) { Text("Hide").font(.subheadline) }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Hide for today")
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ForEach(context.isStale ? [] : context.state.steps.prefix(2)) {
                        StepRow(step: $0, dayID: context.attributes.dayID, showsDetail: false)
                    }
                }
            } compactLeading: {
                Image(systemName: "checklist").accessibilityLabel(context.state.leftText)
            } compactTrailing: {
                Text(context.state.countText).font(.footnote.weight(.semibold))
            } minimal: {
                Text("\(context.state.steps.count)").font(.footnote.weight(.semibold))
                    .accessibilityLabel(context.state.leftText)
            }
            .widgetURL(SpindleLink.list.url)
        }
        .supplementalActivityFamilies([.small])
    }
}

private struct RoutineActivityView: View {
    @Environment(\.activityFamily) private var family
    let attributes: RoutineActivity
    let state: RoutineActivity.ContentState
    /// Past midnight the steps belong to a day that is gone.
    let isOver: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if family != .small {
                HStack(alignment: .firstTextBaseline) {
                    Text(isOver ? "This list has ended" : "\(state.leftText) \(attributes.slot.moment)")
                        .font(SpindleType.display(.title3))
                    Spacer()
                    Button(intent: HideRoutineIntent()) {
                        Text(isOver ? "Close" : "Hide for today").font(.subheadline)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(SpindleColor.inkMuted)
                }
            }
            ForEach(isOver ? [] : state.steps.prefix(family == .small ? 1 : 2)) {
                StepRow(step: $0, dayID: attributes.dayID)
            }
        }
        .padding()
        .foregroundStyle(SpindleColor.ink)
        .widgetURL(SpindleLink.list.url)
    }
}

private extension RoutineActivity.ContentState {
    var leftText: String {
        steps.count == 1 && !isCovered ? "One thing left" : countText
    }

    var countText: String {
        "\(steps.count) \(isCovered ? "optional" : "left")"
    }
}
