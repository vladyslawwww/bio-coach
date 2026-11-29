import BioCoachDomain
import SwiftUI

struct TrainingSetEditor: View {
    @ObservedObject var store: TrainingSessionStore

    var body: some View {
        editorSection
        setListSection
    }

    private var editorSection: some View {
        Section {
            if store.isMinimumViableSession {
                Text("Minimum Viable Session")
                    .font(.caption.bold())
                    .foregroundStyle(.tint)
            }
            TextField("Exercise", text: $store.exerciseName)
                .textInputAutocapitalization(.words)
                .accessibilityIdentifier(AccessibilityID.trainingExerciseField)
            Stepper(value: $store.loadKg, in: 0 ... 400, step: 2.5) {
                LabeledContent("Load") {
                    Text("\(store.loadKg, specifier: "%.1f") kg")
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingLoadStepper)
            Stepper(value: $store.reps, in: 1 ... 50) {
                LabeledContent("Reps") {
                    Text("\(store.reps)")
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingRepsStepper)
            Stepper(value: $store.rir, in: 0 ... 10) {
                LabeledContent("RIR") {
                    Text("\(store.rir)")
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingRIRStepper)
            Stepper(value: $store.mindMuscleConnection, in: 1 ... 5) {
                LabeledContent("MMC") {
                    Text("\(store.mindMuscleConnection)/5")
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingMMCStepper)
            Stepper(value: $store.perceivedTension, in: 1 ... 5) {
                LabeledContent("Tension") {
                    Text("\(store.perceivedTension)/5")
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingTensionStepper)
            Button {
                store.logSet()
            } label: {
                Text(store.editingSetID == nil ? "Log Set" : "Update Set")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier(AccessibilityID.trainingLogSetButton)
            if let message = store.validationMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
            Button("Discard Workout", role: .destructive) {
                store.discardWorkout()
            }
            .accessibilityIdentifier(AccessibilityID.trainingDiscardButton)
        }
    }

    private var setListSection: some View {
        Section("Logged sets") {
            ForEach(store.sets) { set in
                setRow(set)
            }
            if store.canUndoDelete {
                Button("Undo Remove") {
                    store.undoDelete()
                }
                .accessibilityIdentifier(AccessibilityID.trainingUndoDeleteButton)
            }
        }
    }

    private func setRow(_ set: ExerciseSetLog) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(set.exerciseName) \(set.loadKg, specifier: "%.1f") kg x \(set.reps) @ \(set.rir) RIR")
            Text("MMC \(set.mindMuscleConnection)/5, tension \(set.perceivedTension)/5")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Button("Edit") {
                    store.editSet(set)
                }
                .accessibilityIdentifier(AccessibilityID.trainingEditSetButton)
                Button("Delete", role: .destructive) {
                    store.deleteSet(set)
                }
                .accessibilityIdentifier(AccessibilityID.trainingDeleteSetButton)
            }
        }
        .accessibilityIdentifier(AccessibilityID.trainingSetRow)
    }
}
