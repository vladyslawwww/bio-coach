import SpindleDomain
import SwiftUI

/// The monthly fee, and what each visit has cost so far this month.
struct FitNotesGymCostSection: View {
    @ObservedObject var store: TrainingSessionStore
    @State private var fee: Double?
    @State private var couldNotSave = false
    @FocusState private var isEditing: Bool

    private var cost: GymMembershipROI {
        store.gymROI
    }

    private var summary: String {
        if couldNotSave {
            return "Could not save the fee. Try again."
        }
        guard cost.monthlyFee > 0 else { return "Add your fee to see what each visit costs." }
        guard let each = cost.costPerVisit else { return "No gym visits yet this month." }
        let price = each.formatted(.currency(code: cost.currencyCode))
        return cost.visitsInPeriod == 1
            ? "1 visit this month, \(price)."
            : "\(cost.visitsInPeriod) visits this month, \(price) each."
    }

    var body: some View {
        Section {
            LabeledContent("Monthly fee") {
                TextField("None", value: $fee, format: .currency(code: store.currencyCode))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .focused($isEditing)
                    .accessibilityIdentifier("gym.monthlyFee")
            }
            Text(summary)
                .foregroundStyle(SpindlePalette.inkMuted)
                .accessibilityIdentifier("gym.costPerVisit")
        }
        .onAppear { fee = cost.monthlyFee > 0 ? cost.monthlyFee : nil }
        .onChange(of: isEditing) { _, isEditing in
            if !isEditing {
                save()
            }
        }
        .onDisappear(perform: save)
    }

    private func save() {
        guard (fee ?? 0) != cost.monthlyFee else { return }
        Task { couldNotSave = await !store.coordinator.updateMonthlyFee(fee ?? 0) }
    }
}
