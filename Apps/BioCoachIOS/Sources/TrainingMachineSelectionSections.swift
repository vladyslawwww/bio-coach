import BioCoachDomain
import SwiftUI

extension TrainingMachineSelectionView {
    var equipmentSection: some View {
        Group {
            if let venue = store.state.venuePreferences.venues.first(where: {
                $0.id == store.state.draft.venueID
            }), let machines = venue.machines, !machines.isEmpty {
                TrainingMachineEquipmentSection(
                    store: store,
                    venue: venue,
                    machines: machines,
                    visibleAlternativeCount: $visibleAlternativeCount,
                    exerciseEditorRoute: $exerciseEditorRoute
                )
            }
        }
    }

    var selectedExerciseDetails: some View {
        Group {
            if let selected = store.state.venuePreferences.exerciseLibrary?.first(where: {
                $0.id == store.state.draft.exerciseID
            }), let venue = store.state.venuePreferences.venues.first(where: {
                $0.id == store.state.draft.venueID
            }) {
                TrainingSelectedExerciseDetails(
                    selected: selected,
                    venue: venue,
                    exerciseEditorRoute: $exerciseEditorRoute
                )
            }
        }
    }
}

enum TrainingMachineSelectionSupport {
    static func availableEquipment(in venue: TrainingVenueProfile) -> [String] {
        Array(Set(venue.equipment + (venue.machines ?? []).map(\.name))).sorted()
    }
}
