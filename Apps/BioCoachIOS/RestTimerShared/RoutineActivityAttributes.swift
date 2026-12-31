import ActivityKit
import AppIntents
import BioCoachDomain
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

    var routineSlot: RoutineSlot? {
        RoutineSlot.allCases.first { $0.title == slot }
    }
}

struct EndRoutineActivityIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Dismiss routine"
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        for activity in Activity<RoutineActivityAttributes>.activities {
            if let slot = activity.attributes.routineSlot {
                RoutineReminders.dismiss(slot, on: .now, calendar: .current)
            }
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        return .result()
    }
}
