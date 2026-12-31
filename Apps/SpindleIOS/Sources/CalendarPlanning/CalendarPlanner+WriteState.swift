import Foundation
import SpindleAnalytics
import SpindleDomain
import SpindlePersistence
import SpindleSync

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
