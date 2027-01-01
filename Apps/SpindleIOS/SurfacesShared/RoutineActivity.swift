import ActivityKit
import SpindleDomain

/// What is left in one part of the day, kept on the Lock Screen.
struct RoutineActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let steps: [TodayGlance.Step]
        /// Every goal is met, so the steps are optional.
        let isCovered: Bool
    }

    let slot: RoutineSlot
    let dayID: String
}
