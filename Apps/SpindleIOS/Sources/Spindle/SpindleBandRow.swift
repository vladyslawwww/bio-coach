import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// One pillar on the day: its name, its reading and its thread.
struct SpindleBandRow: View {
    let band: SpindleBand
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: open) {
            let layout = typeSize >= .xxLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            VStack(alignment: .leading, spacing: 8) {
                layout {
                    Text(band.pillar.title).font(.body.weight(.semibold)).foregroundStyle(SpindlePalette.ink)
                    if typeSize < .xxLarge {
                        Spacer(minLength: SpindleSpacing.sm)
                    }
                    Text(band.reading, number: SpindlePillar(kind: band.pillar).color).font(.subheadline)
                        .foregroundStyle(SpindlePalette.inkMuted)
                }
                SpindleThreadShape(progress: band.progress ?? 0)
                    .fill(SpindlePillar(kind: band.pillar).color)
                    .opacity(band.progress == nil ? 0.45 : 1)
                    .frame(height: 10)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(band.pillar.title)
        .accessibilityValue(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(AccessibilityID.dayThread)
    }

    private var spoken: String {
        guard let progress = band.progress else { return band.reading }
        let state = band.isWound ? "Done" : "\(Int((progress * 100).rounded())) percent"
        return "\(band.reading). \(state)"
    }
}
