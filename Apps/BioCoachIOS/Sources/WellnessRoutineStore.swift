import BioCoachDomain
import BioCoachPersistence
import Foundation
import SwiftUI

@MainActor
@Observable
final class WellnessRoutineStore {
    var snapshot = WellnessRoutineSnapshot()
    var status: String?
    var canUndoDeletion = false
    let repository: any WellnessRoutineRepositoryProtocol
    var deletedWaterLog: WaterIntakeLog?
    var deletedSupplementLog: SupplementIntakeLog?
    var coachWaterLogsToUndo: [WaterIntakeLog] = []
    var coachSupplementLogsToUndo: [SupplementIntakeLog] = []
    var canUndoCoachReport = false
    var isUpdatingCoachReport = false

    init(repository: any WellnessRoutineRepositoryProtocol = WellnessRoutineRepository.local) {
        self.repository = repository
    }
}
