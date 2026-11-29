import Foundation

enum TodayWidgetLink: String, Codable, Sendable {
    case today = "biocoach://today"
    case checkIn = "biocoach://check-in"
    case training = "biocoach://training"

    init?(url: URL) {
        self.init(rawValue: url.absoluteString)
    }

    var url: URL? {
        URL(string: rawValue)
    }
}
