import BioCoachDomain
import SwiftUI

extension TrainingHistoryView {
    var monthlyFeeBinding: Binding<Double> {
        Binding(
            get: { store.state.monthlyFee },
            set: { newFee in
                Task { await store.updateMonthlyFee(newFee) }
            }
        )
    }

    var monthlyFeeControl: some View {
        Stepper(value: monthlyFeeBinding, in: 0 ... 500, step: 10) {
            LabeledContent("Gym monthly fee") {
                Text(store.state.monthlyFee.formatted(.currency(code: store.currencyCode)))
            }
        }
        .disabled(store.state.isSaving || store.state.isLoading)
        .accessibilityIdentifier(AccessibilityID.trainingMonthlyFeeStepper)
    }

    func membershipROI(_ membership: GymMembershipProfile) -> GymMembershipROI {
        let now = Date()
        let period = Calendar.current.dateInterval(of: .month, for: now)
            ?? DateInterval(start: now, duration: 86400)
        return GymMembershipROI.from(
            sessions: store.state.history,
            membership: membership,
            period: period
        )
    }
}
