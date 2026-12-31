import SwiftUI

struct BioScoreArc: View {
    let score: Int?
    let color: Color
    private let baseSize: CGFloat
    private let maximumScale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.bioSensorySafe) private var sensorySafe
    @ScaledMetric(relativeTo: .subheadline) private var textScale: CGFloat = 1
    @State private var animatedProgress: Double = 0

    /// - Parameter maximumScale: How far the arc may grow with the reader's text size before its row runs out
    /// of room.
    init(score: Int?, color: Color, size: CGFloat, maximumScale: CGFloat = 1.5) {
        self.score = score
        self.color = color
        baseSize = size
        self.maximumScale = maximumScale
    }

    private var size: CGFloat {
        baseSize * min(max(textScale, 1), maximumScale)
    }

    private var targetProgress: Double {
        guard let score else { return 0 }
        return min(max(Double(score) / 100.0, 0), 1)
    }

    var body: some View {
        let lineWidth = max(4.5, size * 0.11)
        ZStack {
            Circle()
                .stroke(
                    BioColor.slateMist.opacity(0.22),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
            if score != nil {
                Circle()
                    .trim(from: 0, to: animatedProgress)
                    .stroke(
                        color,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }
            if let score {
                Text("\(score)")
                    .font(.system(baseSize >= 64 ? .title2 : .subheadline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, lineWidth)
            } else {
                Text("No data")
                    .font(.system(.caption2, design: .rounded, weight: .semibold))
                    .foregroundStyle(BioColor.slateMist)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 4)
            }
        }
        .padding(lineWidth / 2)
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
