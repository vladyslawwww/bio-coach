import BioCoachDomain
import SwiftUI

enum FitNotesGymAction {
    case askCoach, edit, makeCurrent, remove
    case removeMachine(GymMachineProfile)
}

/// One gym with its equipment and machines.
struct FitNotesGymSection: View {
    let gym: TrainingVenueProfile
    let isCurrent: Bool
    let editMachine: (FitNotesMachineEdit) -> Void
    let perform: (FitNotesGymAction) -> Void

    var body: some View {
        Section(gym.name) {
            if !gym.equipment.isEmpty {
                Text(gym.equipment.joined(separator: ", ")).foregroundStyle(.secondary)
            }
            ForEach(gym.machines ?? []) { machine in
                Button {
                    editMachine(FitNotesMachineEdit(gym: gym, machine: machine, isNew: false))
                } label: {
                    label(for: machine)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Edits this machine")
                .swipeActions {
                    Button("Remove", role: .destructive) { perform(.removeMachine(machine)) }
                }
            }
            if isCurrent {
                Label("Current Gym", systemImage: "checkmark.circle")
            } else {
                Button("Use This Gym") { perform(.makeCurrent) }
            }
            Button("Add Machine", systemImage: "plus") {
                editMachine(FitNotesMachineEdit(newMachineAt: gym))
            }
            .accessibilityIdentifier("gym.machine.add")
            Button("Add Machines with Coach", systemImage: "camera") { perform(.askCoach) }
            Button("Edit Gym") { perform(.edit) }
            Button("Remove Gym", role: .destructive) { perform(.remove) }
        }
    }

    private func label(for machine: GymMachineProfile) -> some View {
        VStack(alignment: .leading) {
            Text(machine.name)
            Text(machine.exerciseName).font(.caption).foregroundStyle(.secondary)
            if let settings = machine.settings, !settings.isEmpty {
                Text(settings.keys.sorted().map { "\($0) \(settings[$0, default: ""])" }
                    .joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}
