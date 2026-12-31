import BioCoachAnalytics
import SwiftUI

/// "How do you know?": the rule, the latest reading, what is missing and where it came from.
struct SpindleStrandSources: View {
    let facts: [PillarStrand.Fact]
    @State private var showsSources = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.bioSensorySafe) private var sensorySafe

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(BioMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion)) {
                    showsSources.toggle()
                }
            } label: {
                HStack {
                    Text("How do you know?").font(.body.weight(.semibold))
                    Spacer()
                    Image(systemName: showsSources ? "chevron.up" : "chevron.down")
                        .foregroundStyle(BioColor.inkMuted)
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
                    Divider().overlay(BioColor.strokeSubtle)
                    LabeledContent(fact.label) {
                        Text(fact.value).multilineTextAlignment(.trailing).foregroundStyle(BioColor.ink)
                    }
                    .foregroundStyle(BioColor.inkMuted)
                    .font(.subheadline)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
