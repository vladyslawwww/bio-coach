import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func startWrite() {
        writes.inProgress = true
        isWriting = true
    }

    func endWrite() {
        writes.inProgress = false
        isWriting = false
    }
}
