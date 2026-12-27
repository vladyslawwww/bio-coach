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
    @State private var logFeedbackTick = 0
    @State var chipFeedbackTick = 0
    @Environment(\.bioSensorySafe) var sensorySafe
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.colorScheme) var colorScheme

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
                .bioIconBadge(color: BioColor.strength, size: 38)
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
                        : "Working set · 2-tap capture"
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
            Label(activeTargetSummary(target), systemImage: "scope")
                .font(.caption.weight(.semibold))
                .foregroundStyle(BioColor.strength)
                .accessibilityIdentifier(AccessibilityID.trainingActiveTarget)
        }
        if store.state.draft.editingSetID != nil {
            Label("Editing logged set", systemImage: "pencil")
                .font(.caption.bold())
                .foregroundStyle(BioColor.strength)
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
        scrollableChipRow(
            title: "RIR",
            values: Array(0 ... 10),
            accent: BioColor.physique,
            selection: $store.state.draft.rir
        )
        .accessibilityIdentifier(AccessibilityID.trainingRIRStepper)
        fixedChipRow(
            title: "MMC",
            values: Array(1 ... 5),
            accent: BioColor.strength,
            selection: $store.state.draft.mindMuscleConnection
        )
        .accessibilityIdentifier(AccessibilityID.trainingMMCStepper)
        fixedChipRow(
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
            Label(
                store.state.draft.editingSetID == nil ? "Log Set" : "Update Set",
                systemImage: "checkmark.circle.fill"
            )
        }
        .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.strength))
        .disabled(store.state.isSaving)
        .accessibilityIdentifier(AccessibilityID.trainingLogSetButton)
        if let message = store.state.validationMessage {
            Text(message)
                .font(.footnote)
                .foregroundStyle(BioColor.physique)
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
