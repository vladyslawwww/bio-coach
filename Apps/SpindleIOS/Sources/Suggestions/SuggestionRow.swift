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

/// The one offer on the day. Once tried it says so in the same place, with the way back.
struct SuggestionCard: View {
    let store: SuggestionStore

    var body: some View {
        if let offer = store.offer {
            SpindleSurfaceCard {
                SuggestionRow(suggestion: offer) { SuggestionAnswers(suggestion: offer, store: store) }
            }
        } else if let tried = store.justTried, store.inUse.contains(tried) {
            SpindleSurfaceCard {
                Text("Done: \(tried.title)").font(.body.weight(.semibold))
                Text("Undo it here, or any time under Suggestions in Everything.")
                    .font(.subheadline)
                    .foregroundStyle(SpindlePalette.inkMuted)
                SuggestionUndo(suggestion: tried, store: store)
            }
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(SpindlePalette.ink)
        }
    }
}

struct SuggestionUndo: View {
    let suggestion: Suggestion
    let store: SuggestionStore

    var body: some View {
        Button("Undo") { Task { await store.undo([suggestion]) } }
            .buttonStyle(SpindleSecondaryButtonStyle())
            .accessibilityLabel("Undo: \(suggestion.title)")
            .accessibilityIdentifier(AccessibilityID.suggestionUndo)
    }
}
