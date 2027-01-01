import SpindleDomain
import SwiftUI

/// The rest countdown, shown wherever sets are logged while it runs.
struct RestPill: View {
    private let center = RestTimerCenter.shared

    var body: some View {
        if let timer = center.timer {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                row(remaining: Int(ceil(timer.remaining(at: context.date))))
            }
        }
    }

    private func row(remaining: Int) -> some View {
        HStack(spacing: SpindleSpacing.sm) {
            VStack(alignment: .leading, spacing: 0) {
                Text(remaining > 0 ? formatTime(remaining) : "Ready")
                    .font(SpindleType.display(.title))
                    .monospacedDigit()
                Text(remaining > 0 ? "Rest" : "Rest is over").font(.subheadline)
                    .foregroundStyle(SpindlePalette.inkMuted)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            if remaining > 0 {
                Button("-15 s") { center.adjust(by: -15) }.accessibilityLabel("15 seconds less")
                Button("+15 s") { center.adjust(by: 15) }.accessibilityLabel("15 seconds more")
                Button("Skip") { center.skip() }.accessibilityLabel("Skip rest")
            } else {
                Button("Close") { center.skip() }
            }
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(RestButtonStyle())
        .foregroundStyle(SpindlePalette.ink)
        .sensoryFeedback(.success, trigger: remaining == 0) { _, isOver in isOver }
    }

    private func formatTime(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

private struct RestButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .overlay { Capsule().strokeBorder(SpindlePalette.strokeSubtle, lineWidth: 1.5) }
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
