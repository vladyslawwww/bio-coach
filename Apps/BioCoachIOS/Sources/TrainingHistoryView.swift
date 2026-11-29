import BioCoachDomain
import SwiftUI

/// Workout history and monthly gym cost-per-visit summary for the training screen.
struct TrainingHistoryView: View {
    @ObservedObject var store: TrainingSessionStore

    var body: some View {
        if !store.state.history.isEmpty {
            Section("History") {
                Text("\(store.state.history.count) sessions logged")
                    .accessibilityIdentifier(AccessibilityID.trainingHistoryCount)
                sessionStatusRows
                monthlyFeeControl
                if let cost = store.gymROI.costPerVisit {
                    LabeledContent("Cost per visit") {
                        Text(cost.formatted(.currency(code: store.currencyCode)))
                    }
                    .accessibilityIdentifier(AccessibilityID.trainingCostPerVisit)
                }
                ForEach(store.state.history.reversed()) { session in
                    historyRow(session)
                }
            }
        }
    }

    @ViewBuilder
    private var sessionStatusRows: some View {
        if let finished = store.state.finishedSession {
            Text("Session saved: \(finished.sets.count) sets")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.trainingSessionSaved)
        }
        if let notice = store.state.refreshNotice {
            Text(notice)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var monthlyFeeControl: some View {
        Stepper(value: $store.state.monthlyFee, in: 0 ... 500, step: 10) {
            LabeledContent("Gym monthly fee") {
                Text(store.state.monthlyFee.formatted(.currency(code: store.currencyCode)))
            }
        }
        .accessibilityIdentifier(AccessibilityID.trainingMonthlyFeeStepper)
    }

    private func historyRow(_ session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.startedAt.formatted(date: .abbreviated, time: .omitted))
            Text("\(session.sets.count) sets, \(session.isMinimumViableSession ? "MVS" : "full session")")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
