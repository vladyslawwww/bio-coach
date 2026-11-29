import BioCoachDomain
import SwiftUI

/// Workout history and monthly gym cost-per-visit summary for the training screen.
struct TrainingHistoryView: View {
    @ObservedObject var store: TrainingSessionStore
    @State private var editingSet: HistoricalSetSelection?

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
            .sheet(item: $editingSet) { selection in
                TrainingHistoricalSetEditorView(
                    sessionID: selection.sessionID,
                    set: selection.set,
                    store: store
                )
            }
        }
    }

    @ViewBuilder
    private var sessionStatusRows: some View {
        if let finished = store.state.finishedSession {
            Text(finished.isShortened
                ? "Session saved: \(finished.sets.count) sets · shortened"
                : "Session saved: \(finished.sets.count) sets")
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

    private var monthlyFeeBinding: Binding<Double> {
        Binding(
            get: { store.state.monthlyFee },
            set: { newFee in
                Task { await store.updateMonthlyFee(newFee) }
            }
        )
    }

    private var monthlyFeeControl: some View {
        Stepper(value: monthlyFeeBinding, in: 0 ... 500, step: 10) {
            LabeledContent("Gym monthly fee") {
                Text(store.state.monthlyFee.formatted(.currency(code: store.currencyCode)))
            }
        }
        .disabled(store.state.isSaving || store.state.isLoading)
        .accessibilityIdentifier(AccessibilityID.trainingMonthlyFeeStepper)
    }

    private func historyRow(_ session: WorkoutSession) -> some View {
        let sessionKind = session.isMinimumViableSession ? "MVS" : "full session"
        let location = session.isGymVisit ? "gym" : "home"
        return VStack(alignment: .leading, spacing: 6) {
            Text(session.startedAt.formatted(date: .abbreviated, time: .omitted))
            let shortened = session.isShortened ? ", shortened" : ""
            Text("\(session.sets.count) sets, \(sessionKind), \(location)\(shortened)")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(session.sets) { set in
                Button("Edit \(set.exerciseName) · \(set.loadKg.formatted()) kg × \(set.reps)") {
                    editingSet = HistoricalSetSelection(sessionID: session.id, set: set)
                }
                .font(.caption)
                .disabled(store.state.isSaving || store.state.isLoading)
                .accessibilityIdentifier(AccessibilityID.trainingHistoryEditSetButton)
            }
        }
    }
}

private struct HistoricalSetSelection: Identifiable {
    let id: UUID
    let sessionID: UUID
    let set: ExerciseSetLog

    init(sessionID: UUID, set: ExerciseSetLog) {
        id = set.id
        self.sessionID = sessionID
        self.set = set
    }
}
