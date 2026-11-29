import ActivityKit
import AppIntents
import Foundation

struct RestActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let deadline: Date
    }
}

struct EndRestActivityIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "End rest timer"
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        for activity in Activity<RestActivity>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        return .result()
    }
}
