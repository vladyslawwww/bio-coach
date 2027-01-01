import ActivityKit
import Foundation

/// The rest countdown in the Dynamic Island and on the Lock Screen.
struct RestActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let startedAt: Date
        let deadline: Date
        let exercise: String
        /// What comes after the rest, such as "Set 3 · 20 kg × 12".
        let next: String
    }
}
