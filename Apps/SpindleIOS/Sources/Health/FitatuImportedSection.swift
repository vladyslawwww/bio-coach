import SpindleDomain
import SpindlePersistence
import SwiftUI

/// What the last import brought over, and the way back.
struct FitatuImportedSection: View {
    let health: HealthStore
    let receipt: FoodImportReceipt
    let isBusy: Bool
    let undo: () -> Void

    var body: some View {
        Section("Imported") {
            LabeledContent("Days", value: health.dayCount(receipt.added).formatted())
            LabeledContent("Logged items", value: receipt.added.count.formatted())
            if receipt.skippedDays > 0 {
                LabeledContent("Days kept as logged here", value: receipt.skippedDays.formatted())
            }
            Button("Undo import", role: .destructive, action: undo)
                .disabled(isBusy)
        }
    }
}
