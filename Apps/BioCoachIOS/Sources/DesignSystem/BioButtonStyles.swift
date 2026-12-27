import SwiftUI

struct BioPrimaryButtonStyle: ButtonStyle {
    let accent: Color
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.bioSensorySafe) private var sensorySafe
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(accent: Color = BioColor.strength) {
        self.accent = accent
    }

    func makeBody(configuration: Configuration) -> some View {
        let activeFill = isEnabled ? accent : BioColor.slateMist.opacity(0.40)
        let labelColor: Color = colorScheme == .dark ? BioColor.canvasPrimary : .white
        configuration.label
            .font(.headline)
            .foregroundStyle(labelColor)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, BioSpacing.md)
            .background {
                RoundedRectangle(cornerRadius: BioRadius.button, style: .continuous)
                    .fill(activeFill)
            }
            .scaleEffect(
                configuration.isPressed && !sensorySafe && !reduceMotion ? 0.98 : 1.0
            )
            .opacity(configuration.isPressed ? 0.90 : 1.0)
            .animation(
                BioMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

struct BioSecondaryButtonStyle: ButtonStyle {
    let accent: Color
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.bioSensorySafe) private var sensorySafe
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(accent: Color = BioColor.strength) {
        self.accent = accent
    }

    func makeBody(configuration: Configuration) -> some View {
        let tint = isEnabled ? accent : BioColor.slateMist
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, BioSpacing.md)
            .background {
                RoundedRectangle(cornerRadius: BioRadius.button, style: .continuous)
                    .fill(tint.opacity(0.11))
            }
            .scaleEffect(
                configuration.isPressed && !sensorySafe && !reduceMotion ? 0.985 : 1.0
            )
            .opacity(configuration.isPressed ? 0.86 : 1.0)
            .animation(
                BioMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}
