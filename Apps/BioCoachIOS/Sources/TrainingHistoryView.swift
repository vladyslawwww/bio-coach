import BioCoachDomain
import SwiftUI

/// Workout history and monthly gym cost-per-visit summary for the training screen.
struct TrainingHistoryView: View {
    @ObservedObject var store: TrainingSessionStore
    @State private var editingSet: HistoricalSetSelection?
    @State private var deletingSession: WorkoutSession?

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
        let location = store.state.venuePreferences.venues.first(where: { $0.id == session.venueID })?.name
            ?? (session.isGymVisit ? "gym" : "home")
        return VStack(alignment: .leading, spacing: 6) {
            Text(session.startedAt.formatted(date: .abbreviated, time: .omitted))
            let shortened = session.isShortened ? ", shortened" : ""
            Text("\(session.sets.count) sets, \(sessionKind), \(location)\(shortened)")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(session.sets) { set in
                let setVenueID = set.venueID ?? session.venueID
                let machineName = store.state.venuePreferences.venues
                    .first(where: { $0.id == setVenueID })?.machines?
                    .first(where: { $0.id == set.machineID })?.name
                let machineLabel = machineName.map { " · \($0)" } ?? ""
                Button(
                    "Edit \(set.exerciseName)\(machineLabel) · \(set.loadKg.formatted()) kg × \(set.reps)"
                ) {
                    editingSet = HistoricalSetSelection(sessionID: session.id, set: set)
                }
                .font(.caption)
                .disabled(store.state.isSaving || store.state.isLoading)
                .accessibilityIdentifier(AccessibilityID.trainingHistoryEditSetButton)
            }
            Button("Delete workout", role: .destructive) {
                deletingSession = session
            }
            .font(.caption)
            .disabled(store.state.isSaving || store.state.isLoading)
            .accessibilityIdentifier(AccessibilityID.trainingHistoryDeleteWorkoutButton)
        }
    }

    private func membershipROI(_ membership: GymMembershipProfile) -> GymMembershipROI {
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
