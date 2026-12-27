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
