import BioCoachDomain
import SwiftUI

struct TrainingMachineSwapDefaults: View {
    @ObservedObject var store: TrainingSessionStore
    let venue: TrainingVenueProfile
    let machines: [GymMachineProfile]
    let current: GymMachineProfile

    var body: some View {
        ForEach(venue.swapPreferences ?? []) { preference in
            if
                preference.exerciseID == originExerciseID,
                preference.isDefault,
                let original = machines.first(where: { $0.id == preference.originalMachineID })
            {
                LabeledContent("Default swap", value: replacementName(for: preference))
                Text(
                    "Chosen repeatedly at \(venue.name); this default applies only here "
                        + "and to \(original.name)."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                Button("Undo learned default") {
                    store.undoMachineSwapDefault(
                        venueID: venue.id,
                        exerciseID: preference.exerciseID,
                        originalMachineID: preference.originalMachineID
                    )
                }
                .accessibilityIdentifier(AccessibilityID.trainingMachineUndoDefault)
            }
        }
    }

    private var originExerciseID: String {
        store.state.draft.swapOriginExerciseID
            ?? current.exerciseID
            ?? TrainingExerciseIdentity.id(for: current.exerciseName)
    }

    private func replacementName(for preference: GymMachineSwapPreference) -> String {
        machines.first(where: { $0.id == preference.replacementMachineID })?.name ?? "Saved machine"
    }
}
