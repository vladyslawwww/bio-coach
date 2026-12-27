import BioCoachDomain
import SwiftUI

/// Per-muscle RP biofeedback controls (pump, joint pain, workload) inside the workout finish section.
struct MuscleBiofeedbackSteppersView: View {
    @ObservedObject var hypertrophy: HypertrophyStore
    let muscles: [MuscleGroup]
    let activeMuscle: MuscleGroup
    let isDisabled: Bool

    var body: some View {
        let entry = hypertrophy.feedback(for: activeMuscle)
        if muscles.count > 1 {
            Picker("Feedback muscle", selection: Binding(
                get: { activeMuscle },
                set: { hypertrophy.selectedFeedbackMuscle = $0 }
            )) {
                ForEach(muscles) { item in
                    Text(item.displayName).tag(item)
                }
            }
        }
        Stepper(value: Binding(
            get: { entry.pump },
            set: { hypertrophy.updateFeedback(for: activeMuscle, pump: $0) }
        ), in: 1 ... 4) {
            LabeledContent("\(activeMuscle.displayName) pump") { Text("\(entry.pump)/4") }
        }
        .disabled(isDisabled)
        .accessibilityIdentifier(AccessibilityID.trainingPumpStepper)
        Stepper(value: Binding(
            get: { entry.jointPain },
            set: { hypertrophy.updateFeedback(for: activeMuscle, jointPain: $0) }
        ), in: 1 ... 4) {
            LabeledContent("\(activeMuscle.displayName) joint pain") { Text("\(entry.jointPain)/4") }
        }
        .disabled(isDisabled)
        .accessibilityIdentifier(AccessibilityID.trainingJointPainStepper)
        Stepper(value: Binding(
            get: { entry.workload },
            set: { hypertrophy.updateFeedback(for: activeMuscle, workload: $0) }
        ), in: 1 ... 4) {
            LabeledContent("\(activeMuscle.displayName) workload") { Text("\(entry.workload)/4") }
        }
        .disabled(isDisabled)
        .accessibilityIdentifier(AccessibilityID.trainingWorkloadStepper)
    }
}
