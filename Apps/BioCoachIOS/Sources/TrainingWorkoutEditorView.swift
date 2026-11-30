import BioCoachDomain
import SwiftUI

/// Active workout editor, logged set list, and recovery finish controls.
struct TrainingWorkoutEditorView: View {
    @ObservedObject var store: TrainingSessionStore
    @State private var remainingMinutes = 10
    @State private var plannedExerciseNames = ""

    var body: some View {
        editorSection
        setListSection
        if !store.state.draft.sets.isEmpty {
            shortenSection
        }
        finishSection
    }

    private var editorSection: some View {
        Section {
            editorStatusHeader
            TrainingVenueSessionControlsView(store: store)
            TrainingMachineSelectionView(store: store)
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

    private var shortenSection: some View {
        Section("Shorten this session") {
            Text("How much time remains? Keep your logged sets and choose the unfinished exercises to fit.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Stepper(value: remainingMinutesBinding, in: 0 ... 60) {
                LabeledContent("Time remaining") {
                    Text("\(remainingMinutes) min")
                }
            }
            .accessibilityIdentifier(AccessibilityID.trainingRemainingMinutesStepper)
            .disabled(store.state.draft.isShortened)
            if !store.state.draft.isShortened {
                TextField("Exercises left, in priority order", text: $plannedExerciseNames)
                    .textInputAutocapitalization(.words)
                    .accessibilityIdentifier(AccessibilityID.trainingRemainingExercisesField)
            }
            if !store.state.draft.isShortened {
                Button("Show revised remainder") {
                    let names = plannedExerciseNames
                        .split(separator: ",")
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    let target = store.state.draft.activeTarget ?? TrainingSetTarget(
                        loadKg: store.state.draft.loadKg,
                        reps: store.state.draft.reps,
                        sets: 3
                    )
                    let plan = names.map { name in
                        TrainingExercisePlan(exerciseName: name, target: target, minutesPerSet: 3)
                    }
                    store.shortenWorkout(remainingMinutes: remainingMinutes, plannedExercises: plan)
                }
                .buttonStyle(.bordered)
                .disabled(store.state.isSaving)
                .accessibilityIdentifier(AccessibilityID.trainingShortenButton)
            }
            if store.state.draft.isShortened {
                if store.state.draft.revisedRemainder.isEmpty {
                    Text("No additional work fits. Your logged sets are kept.")
                        .font(.callout)
                        .accessibilityIdentifier(AccessibilityID.trainingRevisedRemainder)
                } else {
                    Text("Revised remainder · \(store.state.draft.remainingTimeMinutes ?? 0) min")
                        .font(.headline)
                    ForEach(store.state.draft.revisedRemainder, id: \.exerciseName) { exercise in
                        LabeledContent(exercise.exerciseName, value: "\(exercise.sets) sets")
                    }
                    .accessibilityIdentifier(AccessibilityID.trainingRevisedRemainder)
                }
            }
        }
    }

    private var remainingMinutesBinding: Binding<Int> {
        Binding(
            get: { store.state.draft.remainingTimeMinutes ?? remainingMinutes },
            set: { remainingMinutes = $0 }
        )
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
