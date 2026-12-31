import Foundation

enum TodayWidgetLink: String, Codable, Sendable {
    case today = "spindle://today"
    case checkIn = "spindle://check-in"
    case training = "spindle://training"

    init?(url: URL) {
        self.init(rawValue: url.absoluteString)
    }

    var url: URL? {
        URL(string: rawValue)
    }
}
