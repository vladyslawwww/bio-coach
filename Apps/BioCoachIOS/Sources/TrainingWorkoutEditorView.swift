import BioCoachDomain
import SwiftUI

/// Active workout editor, logged set list, and recovery finish controls.
struct TrainingWorkoutEditorView: View {
    @ObservedObject var store: TrainingSessionStore
    @Binding var exerciseEditorRoute: TrainingExerciseEditorRoute?
    @State var remainingMinutes = 10
    @State var plannedExerciseNames = ""
    @State private var logFeedbackTick = 0
    @State private var chipFeedbackTick = 0
    @Environment(\.bioSensorySafe) private var sensorySafe
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            exerciseBadgeHeader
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
        .sensoryFeedback(.success, trigger: logFeedbackTick) { _, _ in
            !sensorySafe
        }
        .sensoryFeedback(.selection, trigger: chipFeedbackTick) { _, _ in
            !sensorySafe
        }
    }

    private var exerciseBadgeHeader: some View {
        HStack(spacing: BioSpacing.sm) {
            Image(systemName: "dumbbell.fill")
                .font(.subheadline.weight(.semibold))
                .bioIconBadge(color: BioColor.strength, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(
                    store.state.draft.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "Current exercise"
                        : store.state.draft.exerciseName
                )
                .font(.headline)
                Text(
                    store.state.draft.isMinimumViableSession
                        ? "15-min MVS · quick capture"
                        : "Working set · <=2 taps"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var editorStatusHeader: some View {
        if store.state.draft.isMinimumViableSession {
            Label("Minimum Viable Session", systemImage: "bolt.heart.fill")
                .font(.caption.bold())
                .foregroundStyle(BioColor.consistency)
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
                .foregroundStyle(BioColor.strength)
                .accessibilityIdentifier(AccessibilityID.trainingEditingBanner)
        }
    }

    @ViewBuilder
    private var setMetricSteppers: some View {
        Stepper(value: $store.state.draft.loadKg, in: 0 ... 400, step: 2.5) {
            LabeledContent("Load") {
                Text("\(store.state.draft.loadKg, specifier: "%.1f") kg")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit()
            }
        }
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingLoadStepper)
        Stepper(value: $store.state.draft.reps, in: 1 ... 50) {
            LabeledContent("Reps") {
                Text("\(store.state.draft.reps)")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit()
            }
        }
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingRepsStepper)
        chipRow(
            title: "RIR",
            values: Array(0 ... 10),
            accent: BioColor.physique,
            selection: $store.state.draft.rir
        )
        .accessibilityIdentifier(AccessibilityID.trainingRIRStepper)
        chipRow(
            title: "MMC",
            values: Array(1 ... 5),
            accent: BioColor.strength,
            selection: $store.state.draft.mindMuscleConnection
        )
        .accessibilityIdentifier(AccessibilityID.trainingMMCStepper)
        chipRow(
            title: "Tension",
            values: Array(1 ... 5),
            accent: BioColor.readiness,
            selection: $store.state.draft.perceivedTension
        )
        .accessibilityIdentifier(AccessibilityID.trainingTensionStepper)
    }

    @ViewBuilder
    private var editorActionButtons: some View {
        Button {
            store.logSet()
            if !sensorySafe {
                logFeedbackTick += 1
            }
        } label: {
            Text(store.state.draft.editingSetID == nil ? "Log Set" : "Update Set")
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(BioColor.strength)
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
        accent: Color,
        selection: Binding<Int>
    ) -> some View {
        VStack(alignment: .leading, spacing: BioSpacing.xs) {
            HStack {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(selection.wrappedValue)")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(accent)
            }
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: BioSpacing.xs),
                    count: min(values.count, 6)
                ),
                spacing: BioSpacing.xs
            ) {
                ForEach(values, id: \.self) { value in
                    chipButton(title: title, value: value, accent: accent, selection: selection)
                }
            }
        }
    }

    private func chipButton(
        title: String,
        value: Int,
        accent: Color,
        selection: Binding<Int>
    ) -> some View {
        let isSelected = selection.wrappedValue == value
        return Button {
            let animation = BioMotion.snappy(sensorySafe: sensorySafe, reduceMotion: reduceMotion)
            withAnimation(animation) {
                selection.wrappedValue = value
            }
            if !sensorySafe {
                chipFeedbackTick += 1
            }
        } label: {
            Text("\(value)")
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(isSelected ? accent : .secondary)
                .bioCardChrome(
                    radius: BioRadius.chip,
                    tint: isSelected ? accent : nil,
                    sunken: !isSelected
                )
        }
        .buttonStyle(.plain)
        .disabled(store.state.isSaving)
        .accessibilityLabel("\(title) \(value)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func activeTargetSummary(_ target: TrainingSetTarget) -> String {
        let load = target.loadKg.map { "\($0.formatted(.number.precision(.fractionLength(1)))) kg" }
            ?? "baseline load"
        return "Target: \(load) x \(target.reps) reps for \(target.sets) set(s)"
    }
}
