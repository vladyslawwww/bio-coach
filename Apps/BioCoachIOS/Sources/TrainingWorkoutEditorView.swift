import BioCoachDomain
import SwiftUI

/// Active workout editor, logged set list, and recovery finish controls.
struct TrainingWorkoutEditorView: View {
    @ObservedObject var store: TrainingSessionStore

    var body: some View {
        editorSection
        setListSection
        finishSection
    }

    private var editorSection: some View {
        Section {
            editorStatusHeader
            restTimerSection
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
    private var restTimerSection: some View {
        if !store.restTimerLiveActivityAvailable {
            Text("Live Activity unavailable. The in-app timer still works.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityID.trainingRestTimerUnavailable)
        }
        if let deadline = store.state.restTimer.deadline {
            LabeledContent("Rest timer") {
                Text(deadline, style: .timer)
                    .monospacedDigit()
            }
            .accessibilityIdentifier(AccessibilityID.trainingRestTimerDeadline)
            HStack {
                Button("Restart") {
                    store.restartRestTimer()
                }
                .accessibilityIdentifier(AccessibilityID.trainingRestTimerRestart)
                Button("Skip", role: .destructive) {
                    store.skipRestTimer()
                }
                .accessibilityIdentifier(AccessibilityID.trainingRestTimerSkip)
            }
        } else {
            Button("Start Rest Timer") {
                store.startRestTimer()
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AccessibilityID.trainingRestTimerStart)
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
            store.discardWorkout()
        }
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingDiscardButton)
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
    private var finishSection: some View {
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

    private func activeTargetSummary(_ target: TrainingSetTarget) -> String {
        let load = target.loadKg.map { "\($0.formatted(.number.precision(.fractionLength(1)))) kg" }
            ?? "baseline load"
        return "Target: \(load) x \(target.reps) reps for \(target.sets) set(s)"
    }
}
