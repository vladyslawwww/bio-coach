import SwiftUI

/// A full-width row that opens and closes what comes after it. It always stays in the same place.
struct SpindleDisclosureRow: View {
    let title: String
    /// Regular for rows that already stand under a heading.
    var weight = Font.Weight.semibold
    @Binding var isOpen: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.spindleSensorySafe) private var sensorySafe

    var body: some View {
        Button {
            withAnimation(SpindleMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion)) {
                isOpen.toggle()
            }
        } label: {
            HStack {
                Text(title).font(.body.weight(weight)).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                    .foregroundStyle(SpindlePalette.inkMuted)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(SpindlePalette.ink)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOpen ? "Open" : "Closed")
    }
}
