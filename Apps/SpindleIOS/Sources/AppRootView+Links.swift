import SpindleDomain
import SwiftUI

extension AppRootView {
    var isEntering: Bool {
        sheet != nil || showsCoachSetup || fitNotes.isLoggingExercise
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
        case .coach: navigator.open(.coach)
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
        case .today, .list, .training, .coach: nil
        }
    }
}
