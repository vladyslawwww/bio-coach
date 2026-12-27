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
        let ringButton = Button {
            onSelect(item.pillar)
        } label: {
            VStack(spacing: BioSpacing.xs) {
                BioScoreArc(score: item.score, color: item.pillar.color, size: 52)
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
        return identified(ringButton, for: item.pillar)
    }

    private func accessibleRow(_ item: BioPillarScoreItem) -> some View {
        let rowButton = Button {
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
        return identified(rowButton, for: item.pillar)
    }

    @ViewBuilder
    private func identified(
        _ content: some View,
        for pillar: BioPillar
    ) -> some View {
        switch pillar {
        case .physique:
            content.accessibilityIdentifier(AccessibilityID.physique)
        case .longevity:
            content.accessibilityIdentifier(AccessibilityID.longevity)
        case .strength:
            content.accessibilityIdentifier(AccessibilityID.strength)
        case .consistency:
            content.accessibilityIdentifier(AccessibilityID.consistency)
        case .readiness:
            content.accessibilityIdentifier(AccessibilityID.readiness)
        }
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

struct BioScoreArc: View {
    let score: Int?
    let color: Color
    let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.bioSensorySafe) private var sensorySafe
    @State private var animatedProgress: Double = 0

    private var targetProgress: Double {
        guard let score else { return 0 }
        return min(max(Double(score) / 100.0, 0), 1)
    }

    var body: some View {
        ZStack {
            Canvas { context, canvasSize in
                let lineWidth = max(4.5, canvasSize.width * 0.11)
                let rect = CGRect(origin: .zero, size: canvasSize)
                    .insetBy(dx: lineWidth / 2, dy: lineWidth / 2)
                let center = CGPoint(x: rect.midX, y: rect.midY)
                let radius = min(rect.width, rect.height) / 2
                var track = Path()
                track.addArc(
                    center: center,
                    radius: radius,
                    startAngle: .degrees(-90),
                    endAngle: .degrees(270),
                    clockwise: false
                )
                context.stroke(
                    track,
                    with: .color(BioColor.slateMist.opacity(0.22)),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                if animatedProgress > 0 {
                    var progressPath = Path()
                    progressPath.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(-90 + 360 * animatedProgress),
                        clockwise: false
                    )
                    context.stroke(
                        progressPath,
                        with: .color(color),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                }
            }
            if let score {
                Text("\(score)")
                    .font(.system(size: size * 0.30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            } else {
                Text("--")
                    .font(.system(size: size * 0.24, weight: .semibold, design: .rounded))
                    .foregroundStyle(BioColor.slateMist)
            }
        }
        .frame(width: size, height: size)
        .onAppear { syncProgress() }
        .onChange(of: score) { _, _ in syncProgress() }
    }

    private func syncProgress() {
        let animation = BioMotion.calm(
            sensorySafe: sensorySafe,
            reduceMotion: reduceMotion
        )
        withAnimation(animation) {
            animatedProgress = targetProgress
        }
    }
}
