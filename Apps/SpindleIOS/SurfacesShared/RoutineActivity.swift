import ActivityKit
import SpindleDomain

/// What is left in one part of the day, kept on the Lock Screen.
struct RoutineActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let finished: Int
        let steps: [TodayGlance.Step]
    }

    let slot: RoutineSlot
    let dayID: String
}
