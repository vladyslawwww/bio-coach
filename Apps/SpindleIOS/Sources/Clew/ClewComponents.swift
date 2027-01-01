import OpenUI
import SwiftUI

/// The only components Clew can draw in chat. They show data or suggest a reply, and none of them
/// can change anything. Keep `ClewComponentPrompt` in step when a signature changes.
enum ClewComponents {
    static let library = OpenUILibrary(
        root: ClewStack.self,
        components: [
            ClewStack.self, ClewStats.self, ClewStat.self, ClewTrendChart.self, ClewBarChart.self,
            ClewSteps.self, ClewStep.self, ClewReplies.self,
        ]
    )
}

/// Sends a suggested reply as the user's own message.
struct ClewReplyAction: Equatable {
    let messageID: UUID
    let send: @MainActor (String) -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.messageID == rhs.messageID
    }
}

extension EnvironmentValues {
    /// `nil` hides suggestions, as on older replies.
    @Entry var clewReplyAction: ClewReplyAction?
}

/// The components of one reply, top to bottom.
@OpenUIName("Stack")
@OpenUIComponent
struct ClewStack: View {
    var children: OpenUIChildren

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.lg) { children }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One key number.
@OpenUIName("Stat")
@OpenUIModel
struct ClewStat {
    var label: String
    var value: String
    var note: String?
}

/// Key numbers side by side.
@OpenUIName("Stats")
@OpenUIComponent
struct ClewStats: View {
    var items: [ClewStat]
    @ScaledMetric(relativeTo: .title2) private var minimumWidth: CGFloat = 112

    var body: some View {
        LazyVGrid(
            columns: [GridItem(
                .adaptive(minimum: minimumWidth),
                spacing: SpindleSpacing.md,
                alignment: .topLeading
            )],
            alignment: .leading,
            spacing: SpindleSpacing.md
        ) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.label).font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
                    Text(item.value)
                        .font(SpindleType.display(.title2))
                        .monospacedDigit()
                    if let note = item.note {
                        Text(note).font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// One step of a plan.
@OpenUIName("Step")
@OpenUIModel
struct ClewStep {
    var title: String
    var detail: String?
}

/// A short plan in order.
@OpenUIName("Steps")
@OpenUIComponent
struct ClewSteps: View {
    var title: String
    var items: [ClewStep]

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: SpindleSpacing.sm) {
                    Text((index + 1).formatted())
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(SpindlePalette.inkMuted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.subheadline.weight(.medium))
                        if let detail = item.detail {
                            Text(detail).font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Messages the user can send with one tap.
@OpenUIName("Replies")
@OpenUIComponent
struct ClewReplies: View {
    var options: [String]
    @Environment(\.clewReplyAction) private var replyAction

    var body: some View {
        if let replyAction {
            let suggestions = options.filter { !$0.allSatisfy(\.isWhitespace) }.prefix(3)
            VStack(spacing: SpindleSpacing.xs) {
                ForEach(Array(suggestions.enumerated()), id: \.offset) { index, option in
                    if index == 0 {
                        Button(option) { replyAction.send(option) }.buttonStyle(SpindlePrimaryButtonStyle())
                    } else {
                        Button(option) { replyAction.send(option) }.buttonStyle(SpindleSecondaryButtonStyle())
                    }
                }
            }
            .multilineTextAlignment(.center)
            .accessibilityHint("Sends this message to Clew")
        }
    }
}
