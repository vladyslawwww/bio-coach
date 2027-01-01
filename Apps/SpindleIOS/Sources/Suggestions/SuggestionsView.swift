import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// Everything that could fit better, and everything that already changed, with a way back.
struct SuggestionsView: View {
    let store: SuggestionStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SpindleSpacing.lg) {
                VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
                    Text("What Clew learned from you.")
                        .font(SpindleType.display(.largeTitle))
                        .accessibilityAddTraits(.isHeader)
                    Text("Nothing changes until you say yes, and you can undo all of it.")
                        .foregroundStyle(SpindlePalette.inkMuted)
                }
                .fixedSize(horizontal: false, vertical: true)
                if store.open.isEmpty {
                    Text(
                        store.inUse.isEmpty
                            ? "Nothing yet. Suggestions come from your goals and about two weeks of use."
                            : "Nothing new right now."
                    )
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    section("Suggested", store.open) { SuggestionAnswers(suggestion: $0, store: store) }
                }
                if !store.inUse.isEmpty {
                    section("In use", store.inUse, actions: undo)
                    Button("Undo everything") { Task { await store.undo(store.inUse) } }
                        .buttonStyle(SpindleSecondaryButtonStyle())
                        .accessibilityIdentifier(AccessibilityID.suggestionUndoAll)
                }
            }
            .foregroundStyle(SpindlePalette.ink)
            .padding(.horizontal, SpindleSpacing.lg)
            .padding(.vertical, SpindleSpacing.md)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .spindleCanvasBackground()
        .navigationTitle("Suggestions")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(
        _ title: String,
        _ suggestions: [Suggestion],
        @ViewBuilder actions: @escaping (Suggestion) -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.md) {
            Text(title).font(SpindleType.display(.title3)).accessibilityAddTraits(.isHeader)
            ForEach(suggestions) { suggestion in
                SuggestionRow(suggestion: suggestion) { actions(suggestion) }
                if suggestion != suggestions.last {
                    Divider().overlay(SpindlePalette.strokeSubtle)
                }
            }
        }
    }

    private func undo(_ suggestion: Suggestion) -> some View {
        Button("Undo") { Task { await store.undo([suggestion]) } }
            .buttonStyle(SpindleSecondaryButtonStyle())
            .accessibilityLabel("Undo: \(suggestion.title)")
            .accessibilityIdentifier(AccessibilityID.suggestionUndo)
    }
}
