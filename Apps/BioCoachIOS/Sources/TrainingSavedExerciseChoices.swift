import BioCoachDomain
import SwiftUI

struct TrainingSavedExerciseChoices: View {
    @ObservedObject var store: TrainingSessionStore
    let venue: TrainingVenueProfile
    let current: GymMachineProfile
    @Binding var exerciseEditorRoute: TrainingExerciseEditorRoute?

    var body: some View {
        ForEach(savedExercises) { exercise in
            HStack {
                Button("Use \(exercise.name)") {
                    Task { await store.saveExercise(exercise, selectsForWorkout: true) }
                }
                .accessibilityIdentifier(AccessibilityID.trainingExerciseUseButton)
                Button("Edit") {
                    exerciseEditorRoute = TrainingExerciseEditorRoute(
                        stimulus: current.movementGroup,
                        availableEquipment: TrainingMachineSelectionSupport.availableEquipment(in: venue),
                        existing: exercise
                    )
                }
                .accessibilityIdentifier(AccessibilityID.trainingExerciseEditButton)
            }
        }
    }

    private var savedExercises: [TrainingExerciseDefinition] {
        (store.state.venuePreferences.exerciseLibrary ?? [])
            .filter { $0.stimulus == current.movementGroup }
            .filter { exercise in
                exercise.isSuitable(
                    for: current.movementGroup,
                    availableEquipment: TrainingMachineSelectionSupport.availableEquipment(in: venue)
                )
            }
    }
}
