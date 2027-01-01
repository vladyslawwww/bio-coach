import SpindleAnalytics
import SwiftUI

/// "How do you know?": the rule, the latest reading, what is missing and where it came from.
struct SpindleStrandSources: View {
    let facts: [PillarStrand.Fact]
    @State private var showsSources = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SpindleDisclosureRow(title: "How do you know?", isOpen: $showsSources)
                .accessibilityIdentifier(AccessibilityID.strandSources)
            if showsSources {
                ForEach(facts) { fact in
                    Divider().overlay(SpindlePalette.strokeSubtle)
                    LabeledContent(fact.label) {
                        Text(fact.value).multilineTextAlignment(.trailing).foregroundStyle(SpindlePalette.ink)
                    }
                    .foregroundStyle(SpindlePalette.inkMuted)
                    .font(.subheadline)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
