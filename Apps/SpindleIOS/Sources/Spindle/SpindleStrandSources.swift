import SpindleAnalytics
import SwiftUI

/// "How do you know?": the rule, the latest reading, what is missing and where it came from.
struct SpindleStrandSources: View {
    let facts: [PillarStrand.Fact]
    @State private var showsSources = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.spindleSensorySafe) private var sensorySafe

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(SpindleMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion)) {
                    showsSources.toggle()
                }
            } label: {
                HStack {
                    Text("How do you know?").font(.body.weight(.semibold))
                    Spacer()
                    Image(systemName: showsSources ? "chevron.up" : "chevron.down")
                        .foregroundStyle(SpindlePalette.inkMuted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsSources ? "Open" : "Closed")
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
