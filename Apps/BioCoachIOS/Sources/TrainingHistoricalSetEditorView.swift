import BioCoachDomain
import SwiftUI

struct TrainingHistoricalSetEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: TrainingSessionStore
    private let sessionID: UUID
    private let original: ExerciseSetLog
    @State private var exerciseName: String
    @State private var loadKg: Double
    @State private var reps: Int
    @State private var rir: Int
    @State private var mmc: Int
    @State private var tension: Int
    @State private var validationMessage: String?

    init(sessionID: UUID, set: ExerciseSetLog, store: TrainingSessionStore) {
        self.sessionID = sessionID
        original = set
        self.store = store
        _exerciseName = State(initialValue: set.exerciseName)
        _loadKg = State(initialValue: set.loadKg)
        _reps = State(initialValue: set.reps)
        _rir = State(initialValue: set.rir)
        _mmc = State(initialValue: set.mindMuscleConnection)
        _tension = State(initialValue: set.perceivedTension)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Correct this logged set") {
                    TextField("Exercise", text: $exerciseName)
                        .accessibilityIdentifier(AccessibilityID.trainingHistoryExerciseField)
                    Stepper(value: $loadKg, in: 0 ... 400, step: 2.5) {
                        LabeledContent(
                            "Load",
                            value: "\(loadKg.formatted(.number.precision(.fractionLength(1)))) kg"
                        )
                    }
                    Stepper(value: $reps, in: 1 ... 50) {
                        LabeledContent("Reps", value: "\(reps)")
                    }
                    Stepper(value: $rir, in: 0 ... 10) {
                        LabeledContent("RIR", value: "\(rir)")
                    }
                    Stepper(value: $mmc, in: 1 ... 5) {
                        LabeledContent("MMC", value: "\(mmc)")
                    }
                    Stepper(value: $tension, in: 1 ... 5) {
                        LabeledContent("Tension", value: "\(tension)")
                    }
                }
                if let validationMessage {
                    Text(validationMessage)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Edit Logged Set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.trainingHistoryCancelEditButton)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(store.state.isSaving || store.state.isLoading)
                        .accessibilityIdentifier(AccessibilityID.trainingHistorySaveSetButton)
                }
            }
        }
    }

    private func save() {
        do {
            let revised = try ExerciseSetLog(
                id: original.id,
                exerciseName: exerciseName,
                exerciseID: original.exerciseID,
                machineID: original.machineID,
                venueID: original.venueID,
                loadKg: loadKg,
                reps: reps,
                rir: rir,
                mindMuscleConnection: mmc,
                perceivedTension: tension
            )
            Task {
                if await store.editHistoricalSet(sessionID: sessionID, set: revised) {
                    dismiss()
                } else {
                    validationMessage = store.state.refreshNotice
                        ?? "This session could not be updated. Try again."
                }
            }
        } catch {
            validationMessage = "Check the exercise name and set values."
        }
    }
}
