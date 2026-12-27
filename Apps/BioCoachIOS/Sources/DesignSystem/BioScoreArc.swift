import SwiftUI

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
                    .font(.system(size: size * 0.30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            } else {
                Text("No data")
                    .font(.system(size: max(8, size * 0.16), weight: .semibold, design: .rounded))
                    .foregroundStyle(BioColor.slateMist)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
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
