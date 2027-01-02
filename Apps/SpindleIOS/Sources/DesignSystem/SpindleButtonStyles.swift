import SwiftUI

/// The one main action on a screen. Always ink, because colour is kept for pillars.
struct SpindlePrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(SpindlePalette.canvasPrimary)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, SpindleSpacing.md)
            .background(isEnabled ? SpindlePalette.ink : SpindlePalette.inkMuted, in: .rect(cornerRadius: 27))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Everything else: outlined, so it never competes with the main action.
struct SpindleSecondaryButtonStyle: ButtonStyle {
    var isSelected = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isSelected ? SpindlePalette.canvasPrimary : SpindleTone.ink)
            .frame(minHeight: 44)
            .padding(.horizontal, SpindleSpacing.md)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 22).fill(SpindlePalette.ink)
                } else {
                    RoundedRectangle(cornerRadius: 22).strokeBorder(
                        SpindlePalette.strokeSubtle,
                        lineWidth: 1.5
                    )
                }
            }
            .contentShape(.rect(cornerRadius: 22))
            .opacity(isEnabled ? configuration.isPressed ? 0.7 : 1 : 0.4)
    }
}

/// Plain words that are still a full 44 points to tap. A frame outside the button would not grow its target.
struct SpindleTextButtonStyle: ButtonStyle {
    var fillsWidth = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: 44, maxWidth: fillsWidth ? .infinity : nil, minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
