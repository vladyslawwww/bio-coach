import SpindleAnalytics
import SpindleDomain
import SwiftUI

/// One thing left today: open it, skip it or tick it off.
struct SpindleToDoRow: View {
    let item: EvaluatedRoutineItem
    let actions: SpindleToDoActions

    var body: some View {
        HStack(spacing: SpindleSpacing.sm) {
            Button { actions.start(item) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.item.title).font(.body.weight(.semibold))
                    Text(item.detailText).font(.subheadline).foregroundStyle(SpindlePalette.inkMuted)
                }
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.dayToDoItem)
            Button("Skip") { actions.skip(item) }
                .font(.subheadline)
                .foregroundStyle(SpindlePalette.inkMuted)
                .buttonStyle(SpindleTextButtonStyle())
                .accessibilityLabel("Skip \(item.item.title) today")
            Button { actions.markDone(item) } label: {
                Image(systemName: "circle").font(.title2).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Mark \(item.item.title) done")
        }
        .buttonStyle(.plain)
    }
}
