import BioCoachDomain
import SwiftUI

/// Logged set rows and RP post-session biofeedback finish section for an active workout.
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
        VStack(alignment: .leading, spacing: 6) {
            Text("\(set.exerciseName) \(set.loadKg, specifier: "%.1f") kg x \(set.reps) @ \(set.rir) RIR")
            Text(setDetailText(set))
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
    private var finishSection: some View {
        if !store.state.draft.sets.isEmpty {
            Section("Recovery & RP biofeedback") {
                recoverySteppers
                if hypertrophy.jointPain >= 3 {
                    Text("Joint pain noted. Tap Catalog / Swap above for a low-stress alternative.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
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

    @ViewBuilder
    private var recoverySteppers: some View {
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
        Stepper(value: $hypertrophy.pump, in: 1 ... 4) {
            LabeledContent("Pump") { Text("\(hypertrophy.pump)/4") }
        }
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingPumpStepper)
        Stepper(value: $hypertrophy.jointPain, in: 1 ... 4) {
            LabeledContent("Joint pain") { Text("\(hypertrophy.jointPain)/4") }
        }
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingJointPainStepper)
        Stepper(value: $hypertrophy.workload, in: 1 ... 4) {
            LabeledContent("Workload") { Text("\(hypertrophy.workload)/4") }
        }
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingWorkloadStepper)
    }

    private func setDetailText(_ set: ExerciseSetLog) -> String {
        let name = set.technique.displayName
        return "\(name) · MMC \(set.mindMuscleConnection)/5 · tension \(set.perceivedTension)/5"
    }
}
