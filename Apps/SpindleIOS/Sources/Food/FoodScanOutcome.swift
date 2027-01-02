import SpindleDomain
import SwiftUI

/// What a scan led to when it did not open a food, and what to do instead.
struct FoodScanOutcome: View {
    let finder: FoodFinder
    let open: (Food?) -> Void
    let add: (FoodEditorStart) -> Void
    let search: () -> Void

    var body: some View {
        switch finder.scan {
        case .idle: EmptyView()
        case .lookingUp:
            HStack(spacing: SpindleSpacing.sm) {
                ProgressView()
                Text("Looking up the barcode").font(.callout)
            }
        case .storeCode:
            outcome("This code belongs to the shop, not the product. Search by name instead.") {
                Button("Search", action: search)
            }
        case let .unknown(barcode, name):
            let message = name.map { "\($0) has no complete nutrition numbers yet." }
                ?? "Nobody has added this product yet."
            outcome("\(message) Add it once from the pack, then it scans.") {
                Button("Add product") {
                    add(FoodEditorStart(name: name ?? "", barcode: barcode))
                }
                .accessibilityIdentifier(AccessibilityID.foodAddProduct)
            }
        case let .failed(barcode, message):
            outcome(message) {
                Button("Try again") { Task { await open(finder.lookUp(barcode)) } }
                Button("Type in this product") {
                    add(FoodEditorStart(barcode: barcode))
                }
            }
        }
    }

    private func outcome(_ message: String, @ViewBuilder actions: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            Text(message)
                .font(.callout)
                .foregroundStyle(SpindlePalette.ink)
            ViewThatFits(in: .horizontal) {
                HStack { actions() }
                VStack(alignment: .leading) { actions() }
            }
            .buttonStyle(SpindleSecondaryButtonStyle())
        }
        .onAppear { AccessibilityNotification.Announcement(message).post() }
    }
}
