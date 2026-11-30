import BioCoachDomain
import SwiftUI

struct TrainingMachineAlternatives: View {
    @ObservedObject var store: TrainingSessionStore
    let machines: [GymMachineProfile]
    let current: GymMachineProfile
    @Binding var visibleAlternativeCount: Int

    var body: some View {
        let alternatives = GymMachineAlternativeRanker.rank(
            machines: machines,
            exerciseName: current.exerciseName,
            movementGroup: current.movementGroup,
            excluding: current.id,
            exerciseID: current.exerciseID
        )
        if alternatives.isEmpty {
            Text("No similar equipment is saved at this venue yet.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Text("If this machine is occupied")
                .font(.subheadline)
            ForEach(alternatives.prefix(visibleAlternativeCount)) { alternative in
                Button("Use \(alternative.machine.name) · fit \(alternative.fitScore)") {
                    store.swapDraftMachine(to: alternative.machine.id)
                }
                .accessibilityIdentifier(AccessibilityID.trainingMachineAlternative)
            }
            if alternatives.count > visibleAlternativeCount {
                Button("Show more alternatives") {
                    visibleAlternativeCount += 5
                }
                .accessibilityIdentifier(AccessibilityID.trainingMachineShowMore)
            }
        }
    }
}
