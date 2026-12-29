import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

extension MetricHealthBand {
    var indicatorColor: Color {
        switch self {
        case .optimal: .green
        case .steady: BioColor.strength
        case .needsFocus: .orange
        case .noData: .secondary
        }
    }

    var statusLabel: some View {
        HStack(spacing: 4) {
            Circle().fill(indicatorColor).frame(width: 7, height: 7)
            Text(label).font(.caption2.weight(.semibold))
        }
    }
}

struct HealthScoreHero: View {
    let snapshot: DailyMotivationSnapshot
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        BioSurfaceCard {
            HStack(spacing: BioSpacing.md) {
                BioScoreArc(
                    score: snapshot.scores.overall,
                    color: snapshot.overallBand.indicatorColor,
                    size: 72
                )
                .accessibilityLabel("Overall score \(snapshot.scores.overall) out of 100")
                VStack(alignment: .leading, spacing: BioSpacing.xs) {
                    snapshot.overallBand.statusLabel
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(snapshot.overallBand.indicatorColor.opacity(0.10), in: Capsule())
                    Text(snapshot.motivationHeadline).font(.headline)
                }
            }
            Text(snapshot.motivationDetail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.8)
            Divider()
            let layout = typeSize > .large ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout(spacing: 2))
            layout {
                ForEach(BioPillar.allCases) { pillar in
                    pillarScore(pillar)
                }
            }
        }
    }

    private func pillarScore(_ pillar: BioPillar) -> some View {
        let scores = snapshot.scores
        let score = switch pillar {
        case .physique: scores.physique
        case .longevity: scores.longevity
        case .strength: scores.strength
        case .consistency: scores.consistency
        case .readiness: scores.readiness
        }
        let layout = typeSize > .large ? AnyLayout(HStackLayout()) : AnyLayout(VStackLayout(spacing: 2))
        return layout {
            Text(pillar.title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if typeSize > .large {
                Spacer()
            }
            Text("\(score)").font(.subheadline.bold()).monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
