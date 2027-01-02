import SpindleDomain
import SwiftUI

extension AppRootView {
    var isEntering: Bool {
        sheet != nil || showsClewSetup || fitNotes.isLoggingExercise
    }

    /// Goes there now, or once the open sheet closes, so nothing half-entered is lost.
    func follow(_ link: SpindleLink) {
        guard !isEntering else {
            waitingLink = link
            return
        }
        waitingLink = nil
        switch link {
        case .training: openTraining()
        case .clew: navigator.open(.clew)
        default:
            path = []
            showsList = link == .list
            sheet = link.sheet
        }
    }

    func openNotification(_ link: String) {
        guard !link.isEmpty else { return }
        notificationLink = ""
        if let link = SpindleLink(rawValue: link) {
            follow(link)
        }
        if let pattern = SpindleAppDelegate.openedPatternID {
            SpindleAppDelegate.openedPatternID = nil
            clewStore.showPattern(pattern)
        }
    }
}

private extension SpindleLink {
    var sheet: SpindleSheet? {
        switch self {
        case .checkIn: .checkIn
        case .body: .body
        case .water: .water
        case .supplements: .supplements
        case .caffeine: .caffeine
        case .today, .list, .training, .clew: nil
        }
    }
}
