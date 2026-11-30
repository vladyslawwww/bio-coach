import BioCoachDomain
import SwiftUI

struct TrainingMachineEquipmentSection: View {
    @ObservedObject var store: TrainingSessionStore
    let venue: TrainingVenueProfile
    let machines: [GymMachineProfile]
    @Binding var visibleAlternativeCount: Int
    @Binding var exerciseEditorRoute: TrainingExerciseEditorRoute?

    var body: some View {
        Section("Equipment") {
            machinePicker
            if let current = machines.first(where: { $0.id == store.state.draft.machineID }) {
                TrainingMachineAlternatives(
                    store: store,
                    machines: machines,
                    current: current,
                    visibleAlternativeCount: $visibleAlternativeCount
                )
                Button("Create an exercise option") {
                    exerciseEditorRoute = TrainingExerciseEditorRoute(
                        stimulus: current.movementGroup,
                        availableEquipment: TrainingMachineSelectionSupport.availableEquipment(in: venue),
                        existing: nil
                    )
                }
                .accessibilityIdentifier(AccessibilityID.trainingExerciseCreateButton)
                TrainingSavedExerciseChoices(
                    store: store,
                    venue: venue,
                    current: current,
                    exerciseEditorRoute: $exerciseEditorRoute
                )
                TrainingMachineSwapDefaults(store: store, venue: venue, machines: machines, current: current)
                if let notice = store.state.refreshNotice {
                    Text(notice).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var machinePicker: some View {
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
    }
}
