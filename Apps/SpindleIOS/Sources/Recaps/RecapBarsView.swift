import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// Horizontal evidence bars for a recap page, matching the approved prototype with Dynamic Type and Reduce
/// Motion support.
struct RecapBarsView: View {
    let bars: [PersonalRecap.Bar]
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.spindleSensorySafe) private var sensorySafe

    var body: some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            ForEach(bars) { bar in
                barRow(bar)
            }
        }
    }

    private func barRow(_ bar: PersonalRecap.Bar) -> some View {
        let dye = SpindlePillar(kind: bar.pillar).color
        let layout = typeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: SpindleSpacing.sm))

        return layout {
            Text(bar.label)
                .font(.subheadline)
                .foregroundStyle(SpindlePalette.ink)
                .frame(minWidth: typeSize >= .xxLarge ? nil : 88, alignment: .leading)
            GeometryReader { proxy in
                let width = max(0, proxy.size.width)
                let fillWidth = max(bar.fill > 0 ? 6 : 0, width * bar.fill)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(SpindlePalette.surfaceSunken)
                        .frame(height: 12)
                    Capsule()
                        .fill(dye)
                        .opacity(bar.isMuted ? 0.55 : 1.0)
                        .frame(width: fillWidth, height: 12)
                        .animation(
                            reduceMotion || sensorySafe ? nil : .easeOut(duration: 0.45),
                            value: bar.fill
                        )
                }
            }
            .frame(height: 12)
            .accessibilityHidden(true)
            Text(bar.valueText)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(SpindlePalette.ink)
                .frame(minWidth: typeSize >= .xxLarge ? nil : 54, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bar.label)
        .accessibilityValue(bar.valueText)
    }
}
