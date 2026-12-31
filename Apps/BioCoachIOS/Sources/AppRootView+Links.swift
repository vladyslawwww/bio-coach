import SwiftUI

/// Where a widget, Live Activity or reminder can lead.
enum AppLinkDestination: Equatable {
    case day
    case dayList
    case training
    case checkIn
    case body

    init(_ link: TodayWidgetLink) {
        switch link {
        case .today: self = .day
        case .training: self = .training
        case .checkIn: self = .checkIn
        }
    }

    /// Reminders name either a sheet to open or a part of the day, which shows the list of what is left.
    init(reminder route: String) {
        switch route {
        case "measurements": self = .body
        case "check-in": self = .checkIn
        default: self = .dayList
        }
    }
}

extension AppRootView {
    var isEntering: Bool {
        sheet != nil || fitNotes.isLoggingExercise
    }

    /// Goes there now, or once the open sheet closes, so nothing half-entered is lost.
    func follow(_ destination: AppLinkDestination) {
        guard !isEntering else {
            waitingLink = destination
            return
        }
        waitingLink = nil
        switch destination {
        case .day:
            path = []
        case .dayList:
            path = []
            showsList = true
        case .training:
            openTraining()
        case .checkIn:
            path = []
            sheet = .checkIn
        case .body:
            path = []
            sheet = .body
        }
    }

    func openReminder(_ route: String) {
        guard !route.isEmpty else { return }
        reminderRoute = ""
        follow(AppLinkDestination(reminder: route))
    }
}
