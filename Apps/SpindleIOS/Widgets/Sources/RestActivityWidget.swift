import ActivityKit
import SpindleDomain
import SwiftUI
import WidgetKit

struct RestActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivity.self) { context in
            RestActivityView(state: context.state, isOver: context.isStale)
                .activityBackgroundTint(SpindleColor.ground)
                .activitySystemActionForegroundColor(SpindleColor.ink)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    RestRing(state: context.state, isOver: context.isStale)
                        .frame(width: 44, height: 44)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    RestWords(state: context.state, isOver: context.isStale)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RestTime(state: context.state, isOver: context.isStale)
                        .font(SpindleType.display(.title2))
                        .frame(maxWidth: 76, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    RestButtons(isOver: context.isStale)
                }
            } compactLeading: {
                RestRing(state: context.state, isOver: context.isStale).frame(width: 22, height: 22)
            } compactTrailing: {
                RestTime(state: context.state, isOver: context.isStale)
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: 46)
            } minimal: {
                RestRing(state: context.state, isOver: context.isStale)
            }
            .widgetURL(SpindleLink.training.url)
            .keylineTint(SpindleColor.strength)
        }
        .supplementalActivityFamilies([.small])
    }
}

private struct RestActivityView: View {
    @Environment(\.activityFamily) private var family
    let state: RestActivity.ContentState
    let isOver: Bool

    var body: some View {
        Group {
            if family == .small {
                HStack {
                    RestWords(state: state, isOver: isOver)
                    Spacer(minLength: 4)
                    RestTime(state: state, isOver: isOver).font(SpindleType.display(.title2))
                }
            } else {
                VStack(spacing: 12) {
                    HStack(spacing: 14) {
                        RestRing(state: state, isOver: isOver).frame(width: 52, height: 52)
                        RestWords(state: state, isOver: isOver)
                        Spacer(minLength: 0)
                        RestTime(state: state, isOver: isOver)
                            .font(SpindleType.display(.largeTitle))
                            .frame(maxWidth: 110, alignment: .trailing)
                    }
                    RestButtons(isOver: isOver)
                }
            }
        }
        .padding()
        .foregroundStyle(SpindleColor.ink)
        .widgetURL(SpindleLink.training.url)
    }
}

/// The set that comes next matters more than the one just done, so it goes first.
private struct RestWords: View {
    let state: RestActivity.ContentState
    let isOver: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(state.next, number: SpindleColor.strength).font(.headline)
            Text(state.exercise).font(.subheadline).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct RestTime: View {
    let state: RestActivity.ContentState
    let isOver: Bool

    var body: some View {
        if isOver {
            Text("Ready")
        } else {
            Text(timerInterval: state.startedAt ... state.deadline, countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .contentTransition(.numericText(countsDown: true))
                .accessibilityLabel("Rest left")
        }
    }
}

private struct RestRing: View {
    let state: RestActivity.ContentState
    let isOver: Bool

    var body: some View {
        if isOver {
            Image(systemName: "checkmark.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(SpindleColor.strength)
                .accessibilityHidden(true)
        } else {
            ProgressView(timerInterval: state.startedAt ... state.deadline, countsDown: true) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.circular)
            .tint(SpindleColor.strength)
            .accessibilityHidden(true)
        }
    }
}

private struct RestButtons: View {
    let isOver: Bool

    var body: some View {
        HStack(spacing: 10) {
            if isOver {
                Button(intent: SkipRestIntent()) { label("Close") }
            } else {
                Button(intent: AddRestIntent()) { label("15 s more") }
                Button(intent: SkipRestIntent()) { label("Skip rest") }
            }
        }
        .buttonStyle(.bordered)
        .tint(SpindleColor.ink)
    }

    private func label(_ title: String) -> some View {
        Text(title).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
    }
}
