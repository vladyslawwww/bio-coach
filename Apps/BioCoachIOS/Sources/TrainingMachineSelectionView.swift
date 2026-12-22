import BioCoachDomain
import SwiftUI

/// Machine selection and progressively disclosed occupied-machine alternatives.
struct TrainingMachineSelectionView: View {
    @ObservedObject var store: TrainingSessionStore
    @State var visibleAlternativeCount = 5
    @Binding var exerciseEditorRoute: TrainingExerciseEditorRoute?

    var body: some View {
        equipmentSection
        selectedExerciseDetails
    }
}

struct TrainingExerciseEditorRoute: Identifiable {
    let id = UUID()
    let stimulus: TrainingCoverageGroup
    let availableEquipment: [String]
    let existing: TrainingExerciseDefinition?
}
