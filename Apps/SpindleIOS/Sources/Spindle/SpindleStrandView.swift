import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// One thread on its own: the point in words, the days behind it, then what it rests on.
struct SpindleStrandView: View {
    let strand: PillarStrand
    let band: SpindleBand?
    let goal: PillarGoalThresholds
    let calendar: Calendar
    let navigator: SpindleNavigator

    private var pillar: PillarKind {
        strand.pillar
    }

    private var color: Color {
        SpindlePillar(kind: pillar).color
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SpindleSpacing.lg) {
                today
                SpindlePillarExplanation(pillar: pillar, goal: goal, askClew: navigator.ask)
                Text(strand.takeaway ?? pillar.emptySentence, number: color)
                    .font(SpindleType.display(.title))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if !strand.samples.isEmpty {
                    SpindleStrandChart(strand: strand, calendar: calendar)
                }
                Button(pillar.strandActionTitle) { navigator.act(on: pillar) }
                    .buttonStyle(SpindlePrimaryButtonStyle())
                    .accessibilityIdentifier(AccessibilityID.strandAction)
                if let parts = band?.parts, parts.count > 1 {
                    whatCounts(parts)
                }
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
            Text(band?.reading ?? "", number: color).font(.subheadline)
                .foregroundStyle(SpindlePalette.inkMuted)
            SpindleThreadShape(progress: band?.progress ?? 0)
                .fill(color)
                .opacity(band?.progress == nil ? 0.45 : 1)
                .frame(height: 12)
                .accessibilityHidden(true)
        }
    }

    private func whatCounts(_ parts: [PillarPart]) -> some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            Text("What counts today").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(parts) { part in
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        partTitle(part)
                        Spacer(minLength: SpindleSpacing.sm)
                        partReading(part)
                    }
                    VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
                        partTitle(part)
                        partReading(part)
                    }
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            }
            Text("Each part counts the same.").font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
        }
    }

    private func partTitle(_ part: PillarPart) -> some View {
        Label(part.title, systemImage: part.isMet ? "checkmark.circle.fill" : "circle")
            .accessibilityValue(part.isMet ? "Done" : "Not done yet")
    }

    private func partReading(_ part: PillarPart) -> some View {
        Text(part.reading, number: color).foregroundStyle(SpindlePalette.inkMuted)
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
        Button("Change goal") { navigator.open(.goals) }
            .accessibilityIdentifier(AccessibilityID.strandGoal)
        Button("Longer history") { navigator.present(.analytics(pillar.lens)) }
            .accessibilityIdentifier(AccessibilityID.strandHistory)
        Button("Ask about this") {
            navigator
                .ask("Explain my \(pillar.title.lowercased()) over the last four weeks and what to change.")
        }
        .accessibilityIdentifier(AccessibilityID.strandAsk)
    }
}
