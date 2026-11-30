import BioCoachDomain
import SwiftUI

/// Workout history and monthly gym cost-per-visit summary for the training screen.
struct TrainingHistoryView: View {
    @ObservedObject var store: TrainingSessionStore
    @State var editingSet: HistoricalSetSelection?
    @State var deletingSession: WorkoutSession?

    var body: some View {
        NavigationLink("Memberships & venues") {
            TrainingVenuePreferencesView(store: store)
        }
        .accessibilityIdentifier(AccessibilityID.trainingVenuePreferencesLink)
        if !store.state.history.isEmpty || !store.pendingWorkoutDeletionIDs.isEmpty {
            Section("History") {
                if !store.state.history.isEmpty {
                    Text("\(store.state.history.count) sessions logged")
                        .accessibilityIdentifier(AccessibilityID.trainingHistoryCount)
                }
                if !store.pendingWorkoutDeletionIDs.isEmpty {
                    Text(
                        "Deletion is pending. A remaining Apple Health copy "
                            + "will stay out of training history."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    Button("Retry deletion") {
                        Task { await store.retryPendingWorkoutDeletions() }
                    }
                    .disabled(store.state.isSaving || store.state.isLoading)
                    .accessibilityIdentifier(AccessibilityID.trainingHistoryRetryDeletionButton)
                }
                sessionStatusRows
                if store.state.venuePreferences.memberships.isEmpty {
                    monthlyFeeControl
                    if let cost = store.gymROI.costPerVisit {
                        LabeledContent("Cost per visit") {
                            Text(cost.formatted(.currency(code: store.currencyCode)))
                        }
                        .accessibilityIdentifier(AccessibilityID.trainingCostPerVisit)
                    }
                } else {
                    ForEach(store.state.venuePreferences.memberships) { membership in
                        let roi = membershipROI(membership)
                        LabeledContent("\(membership.name) cost per visit") {
                            Text(roi.costPerVisit.map {
                                $0.formatted(.currency(code: membership.currencyCode))
                            } ?? "No confirmed visits")
                        }
                        .accessibilityIdentifier(AccessibilityID.trainingCostPerVisit)
                    }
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
            .confirmationDialog(
                "Delete this workout?",
                isPresented: Binding(
                    get: { deletingSession != nil },
                    set: {
                        if !$0 {
                            deletingSession = nil
                        }
                    }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete from Bio-Coach and Apple Health", role: .destructive) {
                    guard let session = deletingSession else { return }
                    Task { await store.deleteHistoricalWorkout(id: session.id) }
                    deletingSession = nil
                }
                .accessibilityIdentifier(AccessibilityID.trainingHistoryConfirmDeleteButton)
                Button("Cancel", role: .cancel) { deletingSession = nil }
            } message: {
                Text(
                    "This removes the workout from Bio-Coach training history and its Bio-Coach-created "
                        + "Apple Health record. Other Apple Health workouts stay saved."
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
}

struct HistoricalSetSelection: Identifiable {
    let id: UUID
    let sessionID: UUID
    let set: ExerciseSetLog

    init(sessionID: UUID, set: ExerciseSetLog) {
        id = set.id
        self.sessionID = sessionID
        self.set = set
    }
}
