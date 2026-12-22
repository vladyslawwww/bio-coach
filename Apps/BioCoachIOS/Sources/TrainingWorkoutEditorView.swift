import BioCoachDomain
import SwiftUI

/// Active workout editor, logged set list, and recovery finish controls.
struct TrainingWorkoutEditorView: View {
    @ObservedObject var store: TrainingSessionStore
    @Binding var exerciseEditorRoute: TrainingExerciseEditorRoute?
    @State var remainingMinutes = 10
    @State var plannedExerciseNames = ""

    var body: some View {
        Section {
            editorStatusHeader
            TrainingVenueSessionControlsView(store: store)
        }
        TrainingMachineSelectionView(store: store, exerciseEditorRoute: $exerciseEditorRoute)
        editorSection
        setListSection
        if !store.state.draft.sets.isEmpty {
            shortenSection
        }
        finishSection
    }

    private var editorSection: some View {
        Section {
            Toggle("Gym visit", isOn: $store.state.draft.isGymVisit)
                .disabled(store.state.isSaving)
                .accessibilityIdentifier(AccessibilityID.trainingGymVisitToggle)
            TextField("Exercise", text: $store.state.draft.exerciseName)
                .textInputAutocapitalization(.words)
                .disabled(store.state.isSaving)
                .accessibilityIdentifier(AccessibilityID.trainingExerciseField)
            setMetricSteppers
            editorActionButtons
        }
    }

    @ViewBuilder
    private var editorStatusHeader: some View {
        if store.state.draft.isMinimumViableSession {
            Text("Minimum Viable Session")
                .font(.caption.bold())
                .foregroundStyle(.tint)
        }
        if let target = store.state.draft.activeTarget {
            Text(activeTargetSummary(target))
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.trainingActiveTarget)
        }
        if store.state.draft.editingSetID != nil {
            Text("Editing logged set")
                .font(.caption.bold())
                .foregroundStyle(.tint)
                .accessibilityIdentifier(AccessibilityID.trainingEditingBanner)
        }
    }

    @ViewBuilder
    private var setMetricSteppers: some View {
        Stepper(value: $store.state.draft.loadKg, in: 0 ... 400, step: 2.5) {
            LabeledContent("Load") {
                Text("\(store.state.draft.loadKg, specifier: "%.1f") kg")
            }
        }
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingLoadStepper)
        Stepper(value: $store.state.draft.reps, in: 1 ... 50) {
            LabeledContent("Reps") {
                Text("\(store.state.draft.reps)")
            }
        }
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingRepsStepper)
        Stepper(value: $store.state.draft.rir, in: 0 ... 10) {
            LabeledContent("RIR") {
                Text("\(store.state.draft.rir)")
            }
        }
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingRIRStepper)
        Stepper(value: $store.state.draft.mindMuscleConnection, in: 1 ... 5) {
            LabeledContent("MMC") {
                Text("\(store.state.draft.mindMuscleConnection)/5")
            }
        }
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingMMCStepper)
        Stepper(value: $store.state.draft.perceivedTension, in: 1 ... 5) {
            LabeledContent("Tension") {
                Text("\(store.state.draft.perceivedTension)/5")
            }
        }
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingTensionStepper)
    }

    @ViewBuilder
    private var editorActionButtons: some View {
        Button(store.state.draft.editingSetID == nil ? "Log Set" : "Update Set") {
            store.logSet()
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingLogSetButton)
        if let message = store.state.validationMessage {
            Text(message)
                .font(.footnote)
                .foregroundStyle(.red)
        }
        Button("Discard Workout", role: .destructive) {
            Task { await store.discardWorkout() }
        }
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingDiscardButton)
    }

    private func activeTargetSummary(_ target: TrainingSetTarget) -> String {
        let load = target.loadKg.map { "\($0.formatted(.number.precision(.fractionLength(1)))) kg" }
            ?? "baseline load"
        return "Target: \(load) x \(target.reps) reps for \(target.sets) set(s)"
    }
}
