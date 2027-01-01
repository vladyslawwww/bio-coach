import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// One pillar's goal: its name, the value in its colour, a control, and how it compares.
struct GoalRow<Control: View, More: View>: View {
    let pillar: PillarKind
    let value: String
    let advice: String
    @ViewBuilder let control: Control
    @ViewBuilder let more: More
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: SpindleSpacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: SpindleSpacing.sm))
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pillar.title).font(.body.weight(.semibold))
                    Text(value).font(.headline).foregroundStyle(SpindlePillar(kind: pillar).color)
                }
                .accessibilityElement(children: .combine)
                if !typeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                control
            }
            Text(advice).font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
            more
        }
    }
}
