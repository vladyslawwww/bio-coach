import SwiftUI

extension WellnessRoutineView {
    @ViewBuilder
    var statusInset: some View {
        if let status = store.status {
            HStack {
                Text(status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityID.wellnessStatus)
                if store.canUndoDeletion {
                    Button("Undo") { Task { await store.undoDeletion() } }
                        .accessibilityIdentifier(AccessibilityID.wellnessUndoDeletion)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
    }
}
