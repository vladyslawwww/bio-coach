import BioCoachDomain
import SwiftUI

/// Logged set rows and RP post-session biofeedback finish section.
struct TrainingBiofeedbackSection: View {
    @ObservedObject var store: TrainingSessionStore
    @ObservedObject var hypertrophy: HypertrophyStore

    var body: some View {
        setListSection
        finishSection
    }

    private var setListSection: some View {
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
            let load = set.loadKg.formatted(.number.precision(.fractionLength(0 ... 2)))
            Text(
                "\(set.exerciseName) \(load) kg x \(set.reps) @ \(set.rir) RIR"
            )
            if let machineName {
                Text(machineName).font(.caption).foregroundStyle(.secondary)
            }
            Text(setDetailText(set))
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Button("Edit") { store.editSet(set) }
                    .disabled(store.state.isSaving)
                    .accessibilityIdentifier(AccessibilityID.trainingEditSetButton)
                Button("Delete", role: .destructive) { store.deleteSet(set) }
                    .disabled(store.state.isSaving)
                    .accessibilityIdentifier(AccessibilityID.trainingDeleteSetButton)
            }
            .buttonStyle(.borderless)
        }
        .accessibilityIdentifier(AccessibilityID.trainingSetRow)
    }

    @ViewBuilder
    private var finishSection: some View {
        if !store.state.draft.sets.isEmpty {
            let muscles = hypertrophy.trainedMuscles(in: store.state.draft.sets)
            Section("Recovery & RP biofeedback") {
                Stepper(value: $store.state.soreness, in: 1 ... 5) {
                    LabeledContent("Soreness") { Text("\(store.state.soreness)/5") }
                }
                .disabled(store.state.isSaving)
                .accessibilityIdentifier(AccessibilityID.trainingSorenessStepper)
                Stepper(value: $store.state.energy, in: 1 ... 5) {
                    LabeledContent("Energy") { Text("\(store.state.energy)/5") }
                }
                .disabled(store.state.isSaving)
                .accessibilityIdentifier(AccessibilityID.trainingEnergyStepper)
                if let active = hypertrophy.activeFeedbackMuscle(for: store.state.draft.sets) {
                    MuscleBiofeedbackSteppersView(
                        hypertrophy: hypertrophy,
                        muscles: muscles,
                        activeMuscle: active,
                        isDisabled: store.state.isSaving
                    )
                }
                if hypertrophy.hasElevatedJointPain {
                    Text("Joint pain noted. Tap Catalog / Swap above for a low-stress alternative.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Button {
                    Task { await store.finishWorkout() }
                } label: {
                    Text(store.state.isSaving ? "Saving..." : "Finish Workout").frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .disabled(store.state.isSaving || hypertrophy.isPersisting)
                .accessibilityIdentifier(AccessibilityID.trainingFinishButton)
            }
        }
    }

    private func setDetailText(_ set: ExerciseSetLog) -> String {
        "\(set.technique.displayName) · MMC \(set.mindMuscleConnection)/5 · tension \(set.perceivedTension)/5"
    }
}
