import BioCoachDomain
import SwiftUI

/// Machine selection and progressively disclosed occupied-machine alternatives.
struct TrainingMachineSelectionView: View {
    @ObservedObject var store: TrainingSessionStore
    @State private var visibleAlternativeCount = 5
    @State private var exerciseEditorRoute: TrainingExerciseEditorRoute?

    var body: some View {
        Group {
            if let venue = store.state.venuePreferences.venues.first(where: {
                $0.id == store.state.draft.venueID
            }), let machines = venue.machines, !machines.isEmpty {
                Section("Equipment") {
                    Picker("Machine", selection: Binding(
                        get: { store.state.draft.machineID ?? "" },
                        set: { store.selectDraftMachine($0) }
                    )) {
                        Text("Choose a machine").tag("")
                        ForEach(machines) { machine in
                            Text(machine.name).tag(machine.id)
                        }
                    }
                    .accessibilityIdentifier(AccessibilityID.trainingMachinePicker)
                    .task(id: venue.id) {
                        guard store.state.draft.machineID == nil else { return }
                        let exerciseID = store.state.draft.exerciseID
                            ?? TrainingExerciseIdentity.id(for: store.state.draft.exerciseName)
                        if let matchingMachine = machines.first(where: {
                            $0.exerciseID == exerciseID
                                || TrainingExerciseIdentity.id(for: $0.exerciseName) == exerciseID
                        }) {
                            store.selectDraftMachine(matchingMachine.id)
                        }
                    }
                    if let current = machines.first(where: { $0.id == store.state.draft.machineID }) {
                        let alternatives = GymMachineAlternativeRanker.rank(
                            machines: machines,
                            exerciseName: current.exerciseName,
                            movementGroup: current.movementGroup,
                            excluding: current.id,
                            exerciseID: current.exerciseID
                        )
                        if alternatives.isEmpty {
                            Text("No similar equipment is saved at this venue yet.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("If this machine is occupied")
                                .font(.subheadline)
                            ForEach(alternatives.prefix(visibleAlternativeCount)) { alternative in
                                Button("Use \(alternative.machine.name) · fit \(alternative.fitScore)") {
                                    store.swapDraftMachine(to: alternative.machine.id)
                                }
                                .accessibilityIdentifier(AccessibilityID.trainingMachineAlternative)
                            }
                            if alternatives.count > visibleAlternativeCount {
                                Button("Show more alternatives") {
                                    visibleAlternativeCount += 5
                                }
                                .accessibilityIdentifier(AccessibilityID.trainingMachineShowMore)
                            }
                        }
                        Button("Create an exercise option") {
                            exerciseEditorRoute = TrainingExerciseEditorRoute(
                                stimulus: current.movementGroup,
                                availableEquipment: availableEquipment(in: venue),
                                existing: nil
                            )
                        }
                        .accessibilityIdentifier(AccessibilityID.trainingExerciseCreateButton)
                        let savedExercises = (store.state.venuePreferences.exerciseLibrary ?? [])
                            .filter { $0.stimulus == current.movementGroup }
                            .filter { exercise in
                                exercise.isSuitable(
                                    for: current.movementGroup,
                                    availableEquipment: availableEquipment(in: venue)
                                )
                            }
                        ForEach(savedExercises) { exercise in
                            HStack {
                                Button("Use \(exercise.name)") {
                                    Task { await store.saveExercise(exercise, selectsForWorkout: true) }
                                }
                                .accessibilityIdentifier(AccessibilityID.trainingExerciseUseButton)
                                Button("Edit") {
                                    exerciseEditorRoute = TrainingExerciseEditorRoute(
                                        stimulus: current.movementGroup,
                                        availableEquipment: availableEquipment(in: venue),
                                        existing: exercise
                                    )
                                }
                                .accessibilityIdentifier(AccessibilityID.trainingExerciseEditButton)
                            }
                        }
                        let originExerciseID = store.state.draft.swapOriginExerciseID
                            ?? current.exerciseID
                            ?? TrainingExerciseIdentity.id(for: current.exerciseName)
                        ForEach(venue.swapPreferences ?? []) { preference in
                            if
                                preference.exerciseID == originExerciseID,
                                preference.isDefault,
                                let original = machines
                                    .first(where: { $0.id == preference.originalMachineID })
                            {
                                LabeledContent("Default swap", value: machines.first(where: {
                                    $0.id == preference.replacementMachineID
                                })?.name ?? "Saved machine")
                                Text(
                                    "Chosen repeatedly at \(venue.name); this default applies only here "
                                        + "and to \(original.name)."
                                )
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                Button("Undo learned default") {
                                    store.undoMachineSwapDefault(
                                        venueID: venue.id,
                                        exerciseID: preference.exerciseID,
                                        originalMachineID: preference.originalMachineID
                                    )
                                }
                                .accessibilityIdentifier(AccessibilityID.trainingMachineUndoDefault)
                            }
                        }
                        if let notice = store.state.refreshNotice {
                            Text(notice).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if let selected = store.state.venuePreferences.exerciseLibrary?.first(where: {
                $0.id == store.state.draft.exerciseID
            }), let venue = store.state.venuePreferences.venues.first(where: {
                $0.id == store.state.draft.venueID
            }) {
                Section("Exercise details") {
                    Text("\(selected.primaryMuscle) · \(selected.secondaryMuscles.joined(separator: ", "))")
                        .font(.caption)
                        .accessibilityIdentifier(AccessibilityID.trainingExerciseDetails)
                    ForEach(selected.cues, id: \.self) { cue in
                        Text(cue)
                    }
                    if let url = selected.verifiedDemoURL, let demo = URL(string: url) {
                        Link("Open verified demonstration", destination: demo)
                            .accessibilityIdentifier(AccessibilityID.trainingExerciseVerifiedDemo)
                    }
                    let increment = selected.loadIncrementKg.formatted(.number.precision(.fractionLength(2)))
                    Text(selected.loadType == .bodyweight
                        ? "Calibration: start with a comfortable bodyweight set."
                        : "Calibration: start at \(increment) kg.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier(AccessibilityID.trainingExerciseCalibration)
                    Button("Edit exercise") {
                        exerciseEditorRoute = TrainingExerciseEditorRoute(
                            stimulus: selected.stimulus,
                            availableEquipment: availableEquipment(in: venue),
                            existing: selected
                        )
                    }
                    .accessibilityIdentifier(AccessibilityID.trainingExerciseEditButton)
                }
            }
        }
        .sheet(item: $exerciseEditorRoute) { route in
            TrainingExerciseEditorView(
                store: store,
                stimulus: route.stimulus,
                availableEquipment: route.availableEquipment,
                existing: route.existing
            )
        }
    }

    private func availableEquipment(in venue: TrainingVenueProfile) -> [String] {
        Array(Set(venue.equipment + (venue.machines ?? []).map(\.name))).sorted()
    }
}

private struct TrainingExerciseEditorRoute: Identifiable {
    let id = UUID()
    let stimulus: TrainingCoverageGroup
    let availableEquipment: [String]
    let existing: TrainingExerciseDefinition?
}
