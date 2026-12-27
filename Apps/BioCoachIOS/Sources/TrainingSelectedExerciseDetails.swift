import BioCoachDomain
import SwiftUI

struct TrainingSelectedExerciseDetails: View {
    let selected: TrainingExerciseDefinition
    let venue: TrainingVenueProfile
    @Binding var exerciseEditorRoute: TrainingExerciseEditorRoute?

    var body: some View {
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
            calibrationMessage
            Button("Edit exercise") {
                exerciseEditorRoute = TrainingExerciseEditorRoute(
                    stimulus: selected.stimulus,
                    availableEquipment: TrainingMachineSelectionSupport.availableEquipment(in: venue),
                    existing: selected
                )
            }
            .accessibilityIdentifier(AccessibilityID.trainingExerciseEditButton)
        }
    }

    private var calibrationMessage: some View {
        let increment = selected.loadIncrementKg.formatted(.number.precision(.fractionLength(2)))
        return Text(selected.loadType == .bodyweight
            ? "Calibration: start with a comfortable bodyweight set."
            : "Calibration: start at \(increment) kg.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier(AccessibilityID.trainingExerciseCalibration)
    }
}
