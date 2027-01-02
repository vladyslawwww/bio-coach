import SpindleDomain
import SwiftUI

enum FitNotesGymAction {
    case askClew, edit, makeCurrent, remove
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
                Text(gym.equipment.joined(separator: ", ")).foregroundStyle(SpindlePalette.inkMuted)
            }
            ForEach(gym.machines) { machine in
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
                Label("Current gym", systemImage: "checkmark.circle")
            } else {
                Button("Use this gym") { perform(.makeCurrent) }
            }
            Button("Add machine", systemImage: "plus") {
                editMachine(FitNotesMachineEdit(newMachineAt: gym))
            }
            .accessibilityIdentifier(AccessibilityID.gymAddMachine)
            Button("Add machines with Clew", systemImage: "camera") { perform(.askClew) }
            Button("Edit gym") { perform(.edit) }
            Button("Remove gym", role: .destructive) { perform(.remove) }
        }
    }

    private func exerciseSummary(of machine: GymMachineProfile) -> String {
        let others = machine.exercises.count - 1
        return others > 0 ? "\(machine.exerciseName) and \(others) more" : machine.exerciseName
    }

    private func label(for machine: GymMachineProfile) -> some View {
        VStack(alignment: .leading) {
            Text(machine.name)
            Text(exerciseSummary(of: machine)).font(.footnote)
                .foregroundStyle(SpindlePalette.inkMuted)
            if let settings = machine.settings, !settings.isEmpty {
                Text(settings.keys.sorted().map { "\($0) \(settings[$0, default: ""])" }
                    .joined(separator: " · "))
                    .font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}
