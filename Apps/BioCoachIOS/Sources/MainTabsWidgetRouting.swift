import Foundation

extension ContentView {
    func openTodayWidgetLink(_ url: URL) {
        switch TodayWidgetLink(url: url) {
        case .today:
            selectedTab = 0
        case .checkIn:
            selectedTab = 1
            showsCheckIn = true
        case .training:
            selectedTab = 2
        case nil:
            break
        }
    }
}
