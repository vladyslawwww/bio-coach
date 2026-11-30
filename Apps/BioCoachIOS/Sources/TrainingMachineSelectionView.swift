import BioCoachDomain
import SwiftUI

/// Machine selection and progressively disclosed occupied-machine alternatives.
struct TrainingMachineSelectionView: View {
    @ObservedObject var store: TrainingSessionStore
    @State private var visibleAlternativeCount = 5

    var body: some View {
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
                    let originExerciseID = store.state.draft.swapOriginExerciseID
                        ?? current.exerciseID
                        ?? TrainingExerciseIdentity.id(for: current.exerciseName)
                    ForEach(venue.swapPreferences ?? []) { preference in
                        if
                            preference.exerciseID == originExerciseID,
                            preference.isDefault,
                            let original = machines.first(where: { $0.id == preference.originalMachineID })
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
    }
}
