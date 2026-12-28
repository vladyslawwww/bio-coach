import Foundation

/// Time-of-day grouping for a multi-supplement daily stack.
public enum SupplementTimingSlot: String, Codable, CaseIterable, Identifiable, Sendable {
    case morning
    case withMeal
    case preWorkout
    case evening

    public var id: String {
        rawValue
    }

    public var displayName: String {
        switch self {
        case .morning: "Morning"
        case .withMeal: "With Meal"
        case .preWorkout: "Pre-Workout"
        case .evening: "Evening"
        }
    }

    public var systemImage: String {
        switch self {
        case .morning: "sunrise.fill"
        case .withMeal: "fork.knife"
        case .preWorkout: "bolt.circle.fill"
        case .evening: "moon.stars.fill"
        }
    }

    public var defaultMinuteOfDay: Int {
        switch self {
        case .morning: 480
        case .withMeal: 780
        case .preWorkout: 960
        case .evening: 1290
        }
    }

    public var sortOrder: Int {
        switch self {
        case .morning: 0
        case .withMeal: 1
        case .preWorkout: 2
        case .evening: 3
        }
    }

    public static func inferred(fromMinute minute: Int) -> Self {
        switch minute {
        case ..<660: .morning
        case 660 ..< 900: .withMeal
        case 900 ..< 1140: .preWorkout
        default: .evening
        }
    }
}
