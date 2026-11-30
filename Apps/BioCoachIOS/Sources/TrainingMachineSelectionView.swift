import BioCoachDomain
import SwiftUI

/// Machine selection and progressively disclosed occupied-machine alternatives.
struct TrainingMachineSelectionView: View {
    @ObservedObject var store: TrainingSessionStore
    @State var visibleAlternativeCount = 5
    @State var exerciseEditorRoute: TrainingExerciseEditorRoute?

    var body: some View {
        Group {
            equipmentSection
            selectedExerciseDetails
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
}

struct TrainingExerciseEditorRoute: Identifiable {
    let id = UUID()
    let stimulus: TrainingCoverageGroup
    let availableEquipment: [String]
    let existing: TrainingExerciseDefinition?
}
