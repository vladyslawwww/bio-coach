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
        chipRow(
            title: "RIR",
            values: Array(0 ... 10),
            selection: $store.state.draft.rir
        )
        .accessibilityIdentifier(AccessibilityID.trainingRIRStepper)
        chipRow(
            title: "MMC",
            values: Array(1 ... 5),
            selection: $store.state.draft.mindMuscleConnection
        )
        .accessibilityIdentifier(AccessibilityID.trainingMMCStepper)
        chipRow(
            title: "Tension",
            values: Array(1 ... 5),
            selection: $store.state.draft.perceivedTension
        )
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

    private func chipRow(
        title: String,
        values: [Int],
        selection: Binding<Int>
    ) -> some View {
        VStack(alignment: .leading, spacing: BioSpacing.xs) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: BioSpacing.xs),
                    count: min(values.count, 6)
                ),
                spacing: BioSpacing.xs
            ) {
                ForEach(values, id: \.self) { value in
                    Button {
                        selection.wrappedValue = value
                    } label: {
                        Text("\(value)")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .foregroundStyle(selection.wrappedValue == value ? .primary : .secondary)
                            .bioCardChrome(
                                radius: BioRadius.chip,
                                tint: selection.wrappedValue == value ? BioColor.consistency : nil,
                                sunken: selection.wrappedValue != value
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(store.state.isSaving)
                }
            }
        }
    }

    private func activeTargetSummary(_ target: TrainingSetTarget) -> String {
        let load = target.loadKg.map { "\($0.formatted(.number.precision(.fractionLength(1)))) kg" }
            ?? "baseline load"
        return "Target: \(load) x \(target.reps) reps for \(target.sets) set(s)"
    }
}
