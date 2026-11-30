import BioCoachDomain
import SwiftUI

extension TrainingHistoryView {
    func historyRow(_ session: WorkoutSession) -> some View {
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
}
