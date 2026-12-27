import BioCoachDomain
import SwiftUI

/// Active workout editor, logged set list, and recovery finish controls.
struct TrainingWorkoutEditorView: View {
    @ObservedObject var store: TrainingSessionStore
    @ObservedObject var hypertrophy: HypertrophyStore
    let onOpenExercisePicker: () -> Void
    let onOpenPlateCalculator: () -> Void

    @Binding var exerciseEditorRoute: TrainingExerciseEditorRoute?
    @State var remainingMinutes = 10
    @State var plannedExerciseNames = ""

    var body: some View {
        Section {
            editorStatusHeader
            TrainingVenueSessionControlsView(store: store)
        }
        TrainingMachineSelectionView(store: store, exerciseEditorRoute: $exerciseEditorRoute)
        if let plannedDay = store.state.draft.plannedDay {
            plannedSlotsSection(plannedDay)
        }
        editorSection
        if !store.state.draft.sets.isEmpty {
            shortenSection
        }
        TrainingBiofeedbackSection(store: store, hypertrophy: hypertrophy)
    }

    private func plannedSlotsSection(_ day: MesocycleDay) -> some View {
        Section(day.title) {
            ForEach(day.slots) { slot in
                Button {
                    store.applyPlannedSlot(slot)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(slot.exerciseName)
                                .font(.subheadline.bold())
                            Text(slotSummary(slot))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if store.state.draft.exerciseName == slot.exerciseName {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.tint)
                        }
                    }
                }
                .disabled(store.state.isSaving || store.state.draft.editingSetID != nil)
            }
        }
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
            exerciseToolsRow
            Picker("Set technique", selection: $store.state.draft.technique) {
                ForEach(SetTechnique.allCases) { technique in
                    Text(technique.displayName).tag(technique)
                }
            }
            .disabled(store.state.isSaving)
            .accessibilityIdentifier(AccessibilityID.trainingTechniquePicker)
            setMetricSteppers
            editorActionButtons
        }
    }

    private var exerciseToolsRow: some View {
        HStack(spacing: 12) {
            Button("Catalog / Swap", action: onOpenExercisePicker)
                .buttonStyle(.bordered)
                .disabled(store.state.isSaving || hypertrophy.isPersisting)
                .accessibilityIdentifier(AccessibilityID.trainingExercisePickerButton)
            Button("Plates & Warm-up", action: onOpenPlateCalculator)
                .buttonStyle(.bordered)
                .disabled(store.state.isSaving)
                .accessibilityIdentifier(AccessibilityID.trainingPlateCalcButton)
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

    private var activeLoadStepKg: Double {
        let step = ExerciseCatalog.match(name: store.state.draft.exerciseName)?
            .equipment.defaultLoadStepKg ?? 2.5
        return step > 0 ? step : 2.5
    }

    @ViewBuilder
    private var setMetricSteppers: some View {
        Stepper(value: $store.state.draft.loadKg, in: 0 ... 400, step: activeLoadStepKg) {
            LabeledContent("Load") {
                Text("\(store.state.draft.loadKg.formatted(.number.precision(.fractionLength(0 ... 2)))) kg")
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
        Button {
            store.logSet()
        } label: {
            Text(store.state.draft.editingSetID == nil ? "Log Set" : "Update Set").frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .frame(maxWidth: .infinity)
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

    private func slotSummary(_ slot: PlannedExerciseSlot) -> String {
        "\(slot.targetSets) sets · \(slot.minReps)-\(slot.maxReps) reps · \(slot.targetRIR) RIR"
    }

    private func activeTargetSummary(_ target: TrainingSetTarget) -> String {
        let load = target.loadKg.map { "\($0.formatted(.number.precision(.fractionLength(1)))) kg" }
            ?? "baseline load"
        return "Target: \(load) x \(target.reps) reps for \(target.sets) set(s)"
    }
}
