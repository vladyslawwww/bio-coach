import SpindleDomain
import SwiftUI

/// The gym's machines in the exercise picker. A machine with several exercises opens to show them, and a
/// search
/// lists the matching exercises directly.
struct FitNotesGymMachineRows: View {
    let gym: TrainingVenueProfile
    let query: String
    /// Names the catalog search found, which also covers other languages and typos.
    let foundExercises: Set<String>
    let onSelect: (FitNotesExerciseSelection) -> Void

    var body: some View {
        let machines = gym.machines.filter { !exercises(of: $0).isEmpty }
        if !machines.isEmpty {
            Section(gym.name) {
                ForEach(machines) { machine in
                    let exercises = exercises(of: machine)
                    if query.isEmpty, exercises.count > 1 {
                        DisclosureGroup {
                            ForEach(exercises) { exercise in
                                Button(exercise.name) { select(exercise, on: machine) }
                            }
                        } label: {
                            VStack(alignment: .leading) {
                                Text(machine.name)
                                Text("\(exercises.count) exercises")
                                    .font(.footnote).foregroundStyle(SpindlePalette.inkMuted)
                            }
                        }
                    } else {
                        ForEach(exercises) { exercise in
                            Button { select(exercise, on: machine) } label: {
                                VStack(alignment: .leading) {
                                    Text(exercise.name)
                                    Text(machine.name).font(.footnote)
                                        .foregroundStyle(SpindlePalette.inkMuted)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func exercises(of machine: GymMachineProfile) -> [GymMachineProfile.Exercise] {
        guard !query.isEmpty, !machine.name.localizedCaseInsensitiveContains(query) else {
            return machine.exercises
        }
        return machine.exercises.filter {
            $0.name.localizedCaseInsensitiveContains(query) || foundExercises.contains($0.name)
        }
    }

    private func select(_ exercise: GymMachineProfile.Exercise, on machine: GymMachineProfile) {
        onSelect(FitNotesExerciseSelection(
            name: exercise.name,
            exerciseID: exercise.id,
            loadKg: nil,
            reps: nil,
            restSeconds: nil,
            gymID: gym.id,
            machineID: machine.id,
            category: .machine
        ))
    }
}
