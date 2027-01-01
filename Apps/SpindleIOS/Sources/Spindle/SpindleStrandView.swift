import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// One thread on its own: the point in words, the days behind it, then what it rests on.
struct SpindleStrandView: View {
    let strand: PillarStrand
    let band: SpindleBand?
    let calendar: Calendar
    let navigator: SpindleNavigator

    private var pillar: PillarKind {
        strand.pillar
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SpindleSpacing.lg) {
                today
                Text(strand.takeaway ?? pillar.emptySentence)
                    .font(SpindleType.display(.title))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if !strand.samples.isEmpty {
                    SpindleStrandChart(strand: strand, calendar: calendar)
                }
                Button(pillar.strandActionTitle) { navigator.act(on: pillar) }
                    .buttonStyle(SpindlePrimaryButtonStyle())
                    .accessibilityIdentifier(AccessibilityID.strandAction)
                SpindleStrandSources(facts: strand.facts)
                further
            }
            .foregroundStyle(SpindlePalette.ink)
            .padding(.horizontal, SpindleSpacing.lg)
            .padding(.vertical, SpindleSpacing.md)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .spindleCanvasBackground()
        .navigationTitle(pillar.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var today: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            Text(band?.reading ?? "").font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
            SpindleThreadShape(progress: band?.progress ?? 0)
                .fill(SpindlePillar(kind: pillar).color)
                .opacity(band?.progress == nil ? 0.45 : 1)
                .frame(height: 12)
                .accessibilityHidden(true)
        }
    }

    private var further: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: SpindleSpacing.sm) { furtherButtons }
            VStack(alignment: .leading, spacing: SpindleSpacing.xs) { furtherButtons }
        }
        .buttonStyle(SpindleSecondaryButtonStyle())
    }

    @ViewBuilder
    private var furtherButtons: some View {
        Button("Longer history") { navigator.present(.analytics(pillar.lens)) }
            .accessibilityIdentifier(AccessibilityID.strandHistory)
        Button("Ask about this") {
            navigator
                .ask("Explain my \(pillar.title.lowercased()) over the last four weeks and what to change.")
        }
        .accessibilityIdentifier(AccessibilityID.strandAsk)
    }
}
