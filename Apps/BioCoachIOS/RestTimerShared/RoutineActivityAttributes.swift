import ActivityKit
import AppIntents
import Foundation

struct RoutineActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let completed: Int
        let pendingIDs: [String]

        var remaining: Int {
            pendingIDs.count
        }
    }

    let slot: String
}

struct EndRoutineActivityIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Dismiss routine"
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        for activity in Activity<RoutineActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        return .result()
    }
}
