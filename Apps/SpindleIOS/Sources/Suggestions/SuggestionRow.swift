import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// What would change, and the numbers behind it. The buttons come from where it is shown.
struct SuggestionRow<Actions: View>: View {
    let suggestion: Suggestion
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(suggestion.title).font(.body.weight(.semibold))
                Text(suggestion.reason, number: SpindlePillar(kind: suggestion.pillar).color)
                    .font(.subheadline)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: SpindleSpacing.md) { actions }
                VStack(alignment: .leading, spacing: 0) { actions }
            }
            .font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(SpindlePalette.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Try it, or keep things as they are.
struct SuggestionAnswers: View {
    let suggestion: Suggestion
    let store: SuggestionStore

    var body: some View {
        Button("Try it") { Task { await store.start(suggestion) } }
            .buttonStyle(SpindleSecondaryButtonStyle())
            .accessibilityLabel("Try it: \(suggestion.title)")
            .accessibilityIdentifier(AccessibilityID.suggestionTry)
        Button("Not for me") { Task { await store.refuse(suggestion) } }
            .buttonStyle(SpindleTextButtonStyle())
            .accessibilityLabel("Not for me: \(suggestion.title)")
            .accessibilityIdentifier(AccessibilityID.suggestionRefuse)
    }
}
