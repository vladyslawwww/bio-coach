import Foundation
import SpindleDomain

struct FitNotesMachineEdit: Identifiable {
    let gym: TrainingVenueProfile
    let machine: GymMachineProfile
    let isNew: Bool

    var id: String {
        machine.id
    }
}

extension FitNotesMachineEdit {
    init(newMachineAt gym: TrainingVenueProfile) {
        self.init(
            gym: gym,
            machine: GymMachineProfile(
                id: UUID().uuidString, name: "", exerciseName: "", movementGroup: .push
            ),
            isNew: true
        )
    }
}

extension TrainingCoverageGroup {
    var title: String {
        switch self {
        case .lowerBody: "Lower body"
        case .hipHinge: "Hip hinge"
        case .push: "Push"
        case .pull: "Pull"
        case .trunk: "Trunk"
        }
    }
}
