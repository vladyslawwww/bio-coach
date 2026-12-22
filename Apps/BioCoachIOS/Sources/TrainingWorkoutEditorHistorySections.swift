import BioCoachDomain
import SwiftUI

extension TrainingWorkoutEditorView {
    var setListSection: some View {
        Section("Logged sets") {
            ForEach(store.state.draft.sets) { set in
                setRow(set)
            }
            if store.state.canUndoDelete {
                Button("Undo Remove") {
                    store.undoDelete()
                }
                .disabled(store.state.isSaving)
                .accessibilityIdentifier(AccessibilityID.trainingUndoDeleteButton)
            }
        }
    }

    private func setRow(_ set: ExerciseSetLog) -> some View {
        let machineName = store.state.venuePreferences.venues
            .first(where: { $0.id == (set.venueID ?? store.state.draft.venueID) })?
            .machines?.first(where: { $0.id == set.machineID })?.name
        return VStack(alignment: .leading, spacing: 6) {
            Text("\(set.exerciseName) \(set.loadKg, specifier: "%.1f") kg x \(set.reps) @ \(set.rir) RIR")
            if let machineName {
                Text(machineName).font(.caption).foregroundStyle(.secondary)
            }
            Text("MMC \(set.mindMuscleConnection)/5, tension \(set.perceivedTension)/5")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Button("Edit") {
                    store.editSet(set)
                }
                .disabled(store.state.isSaving)
                .accessibilityIdentifier(AccessibilityID.trainingEditSetButton)
                Button("Delete", role: .destructive) {
                    store.deleteSet(set)
                }
                .disabled(store.state.isSaving)
                .accessibilityIdentifier(AccessibilityID.trainingDeleteSetButton)
            }
        }
        .accessibilityIdentifier(AccessibilityID.trainingSetRow)
    }

    @ViewBuilder
    var finishSection: some View {
        if !store.state.draft.sets.isEmpty {
            Section("Recovery check") {
                Stepper(value: $store.state.soreness, in: 1 ... 5) {
                    LabeledContent("Soreness") {
                        Text("\(store.state.soreness)/5")
                    }
                }
                .disabled(store.state.isSaving)
                .accessibilityIdentifier(AccessibilityID.trainingSorenessStepper)
                Stepper(value: $store.state.energy, in: 1 ... 5) {
                    LabeledContent("Energy") {
                        Text("\(store.state.energy)/5")
                    }
                }
                .disabled(store.state.isSaving)
                .accessibilityIdentifier(AccessibilityID.trainingEnergyStepper)
                Button(store.state.isSaving ? "Saving..." : "Finish Workout") {
                    Task { await store.finishWorkout() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(store.state.isSaving)
                .accessibilityIdentifier(AccessibilityID.trainingFinishButton)
            }
        }
    }
}
