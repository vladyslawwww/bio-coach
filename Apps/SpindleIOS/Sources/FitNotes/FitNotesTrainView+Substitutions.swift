import SpindleDomain
import SwiftUI

extension FitNotesTrainView {
    @ViewBuilder
    func substitutionMenu(for group: FitNotesExerciseGroup) -> some View {
        let preferences = trainingStore.state.gyms
        if
            let gym = preferences.venues.first(where: { $0.id == preferences.defaultVenueID }),
            let movement = movementGroup(for: group, preferences: preferences, gym: gym)
        {
            let options = gym.substitutions(
                movement: movement,
                exercise: group.exerciseName,
                excludingMachineID: group.entries.last?.loggedSet.machineID,
                library: preferences.exerciseLibrary
            )
            if !options.exercises.isEmpty || !options.machines.isEmpty {
                Menu("Swap Exercise", systemImage: "arrow.left.arrow.right") {
                    ForEach(options.machines) { option in
                        Button("\(option.exercise.name), \(option.machine.name)") {
                            swapExercise(group, to: FitNotesExerciseSelection(
                                name: option.exercise.name,
                                exerciseID: option.exercise.id,
                                loadKg: nil,
                                reps: group.defaultReps,
                                restSeconds: group.restSeconds,
                                gymID: gym.id,
                                machineID: option.machine.id,
                                category: .machine
                            ))
                        }
                    }
                    ForEach(options.exercises) { exercise in
                        Button(exercise.name) {
                            swapExercise(group, to: FitNotesExerciseSelection(
                                name: exercise.name,
                                exerciseID: exercise.id,
                                loadKg: nil,
                                reps: group.defaultReps,
                                restSeconds: group.restSeconds,
                                gymID: gym.id,
                                category: exercise.exerciseCategory
                            ))
                        }
                    }
                }
            }
        }
    }

    private func movementGroup(
        for group: FitNotesExerciseGroup, preferences: GymSettings, gym: TrainingVenueProfile
    ) -> TrainingCoverageGroup? {
        let name = group.exerciseName
        if let saved = preferences.exerciseLibrary.first(where: {
            $0.id == group.exerciseID || $0.name.caseInsensitiveCompare(name) == .orderedSame
        }) {
            return saved.stimulus
        }
        if let machine = gym.machines.first(where: {
            $0.exerciseID == group.exerciseID || $0.exerciseName.caseInsensitiveCompare(name) == .orderedSame
        }) {
            return machine.movementGroup
        }
        // A machine's movement describes its main exercise only, so its other exercises are looked up here.
        switch ExerciseCatalog.match(name: name)?.primaryMuscle {
        case .chest, .frontDelts, .sideDelts, .triceps: return .push
        case .backLats, .upperBack, .rearDelts, .biceps, .forearms: return .pull
        case .abs: return .trunk
        case .quads, .calves: return .lowerBody
        case .glutes, .hamstrings: return .hipHinge
        case nil: return nil
        }
    }

    private func swapExercise(_ group: FitNotesExerciseGroup, to replacement: FitNotesExerciseSelection) {
        let date = fitNotes.selectedDate
        let key = fitNotes.dayKey(for: date)
        let previous = FitNotesDayGrouper.normalizedKey(name: group.exerciseName, id: group.exerciseID)
        fitNotes.queuedByDay[key]?.removeAll {
            FitNotesDayGrouper.normalizedKey(name: $0.exerciseName, id: $0.exerciseID) == previous
        }
        fitNotes.queueExercise(WorkoutRoutineExercise(
            exerciseName: replacement.name,
            exerciseID: replacement.exerciseID,
            defaultSets: group.target?.defaultSets ?? 3,
            defaultReps: replacement.reps ?? fitNotes.trainingStyle.repRangeMax,
            restSeconds: replacement.restSeconds ?? fitNotes.trainingStyle.defaultRestSeconds
        ), on: date)
        activeExercise = replacement
    }
}
