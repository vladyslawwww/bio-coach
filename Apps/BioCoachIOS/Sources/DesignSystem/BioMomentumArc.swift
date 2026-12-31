import BioCoachDomain
import SwiftUI

struct BioMomentumArc: View {
    let scores: CoachPillarScores?
    let size: CGFloat

    @Environment(\.bioSensorySafe) private var sensorySafe
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animatedFraction: Double = 0

    init(scores: CoachPillarScores?, size: CGFloat = 112) {
        self.scores = scores
        self.size = size
    }

    private var targetFraction: Double {
        guard let scores else { return 0 }
        return min(max(Double(scores.overall) / 100.0, 0), 1)
    }

    var body: some View {
        let strokeWidth = max(9, size * 0.095)
        ZStack {
            Circle()
                .stroke(
                    BioColor.slateMist.opacity(0.16),
                    style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                )
            if scores != nil {
                Circle()
                    .trim(from: 0, to: animatedFraction)
                    .stroke(
                        AngularGradient(
                            colors: [
                                BioColor.physique,
                                BioColor.consistency,
                                BioColor.longevity,
                                BioColor.strength,
                                BioColor.readiness,
                                BioColor.physique,
                            ],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 1) {
                if let scores {
                    Text("\(scores.overall)")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text("SCORE")
                        .font(.caption2.weight(.semibold))
                        .tracking(1.0)
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: "sun.horizon.fill")
                        .font(.title.weight(.semibold))
                        .foregroundStyle(BioColor.physique)
                    Text("READY")
                        .font(.caption2.weight(.semibold))
                        .tracking(1.0)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(strokeWidth)
        }
        .padding(strokeWidth / 2)
        .frame(width: size, height: size)
        .onAppear { syncFraction() }
        .onChange(of: scores?.overall) { _, _ in syncFraction() }
        .accessibilityHidden(true)
    }

    private func syncFraction() {
        let animation = BioMotion.calm(
            sensorySafe: sensorySafe,
            reduceMotion: reduceMotion
        )
        withAnimation(animation) {
            animatedFraction = targetFraction
        }
    }
}
