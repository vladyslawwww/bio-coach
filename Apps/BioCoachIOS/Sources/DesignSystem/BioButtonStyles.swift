import SwiftUI

/// The one main action on a screen. Always ink, because colour is kept for pillars.
struct BioPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(BioColor.canvasPrimary)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, BioSpacing.md)
            .background(isEnabled ? BioColor.ink : BioColor.inkMuted, in: .rect(cornerRadius: 27))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Everything else: outlined, so it never competes with the main action.
struct BioSecondaryButtonStyle: ButtonStyle {
    var isSelected = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isSelected ? BioColor.canvasPrimary : BioColor.ink)
            .frame(minHeight: 44)
            .padding(.horizontal, BioSpacing.md)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 22).fill(BioColor.ink)
                } else {
                    RoundedRectangle(cornerRadius: 22).strokeBorder(BioColor.strokeSubtle, lineWidth: 1.5)
                }
            }
            .contentShape(.rect(cornerRadius: 22))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Plain words that are still a full 44 points to tap. A frame outside the button would not grow its target.
struct BioTextButtonStyle: ButtonStyle {
    var fillsWidth = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: 44, maxWidth: fillsWidth ? .infinity : nil, minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
