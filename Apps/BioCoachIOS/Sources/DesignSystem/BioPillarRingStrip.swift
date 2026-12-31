import SwiftUI

struct BioPillarScoreItem: Identifiable, Sendable {
    let pillar: BioPillar
    let score: Int?
    let accessibilityIdentifier: String

    var id: BioPillar {
        pillar
    }
}

struct BioPillarRingStrip: View {
    let items: [BioPillarScoreItem]
    let onSelect: (BioPillar) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: BioSpacing.sm) {
                ForEach(items) { item in
                    accessibleRow(item)
                }
            }
        } else {
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: BioSpacing.xs), count: 5),
                spacing: BioSpacing.sm
            ) {
                ForEach(items) { item in
                    compactRing(item)
                }
            }
        }
    }

    private func compactRing(_ item: BioPillarScoreItem) -> some View {
        Button {
            onSelect(item.pillar)
        } label: {
            VStack(spacing: BioSpacing.xs) {
                BioScoreArc(score: item.score, color: item.pillar.color, size: 52, maximumScale: 1.15)
                Text(item.pillar.title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(for: item))
        .accessibilityHint("Opens pillar explanation and data.")
        .accessibilityIdentifier(item.accessibilityIdentifier)
    }

    private func accessibleRow(_ item: BioPillarScoreItem) -> some View {
        Button {
            onSelect(item.pillar)
        } label: {
            HStack(spacing: BioSpacing.sm) {
                BioScoreArc(score: item.score, color: item.pillar.color, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.pillar.fullTitle)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(scoreDescription(for: item.score))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(BioSpacing.sm)
            .bioCardChrome(radius: BioRadius.chip, sunken: true)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(for: item))
        .accessibilityHint("Opens pillar explanation and data.")
        .accessibilityIdentifier(item.accessibilityIdentifier)
    }

    private func scoreDescription(for score: Int?) -> String {
        guard let score else { return "No data" }
        return "\(score) of 100"
    }

    private func accessibilityLabel(for item: BioPillarScoreItem) -> String {
        guard let score = item.score else {
            return "\(item.pillar.fullTitle): No data"
        }
        return "\(item.pillar.fullTitle): \(score) out of 100"
    }
}
