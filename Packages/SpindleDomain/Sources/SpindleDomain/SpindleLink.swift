public import Foundation

/// A screen that a widget, notification, Live Activity or watch face can open.
public enum SpindleLink: String, Codable, CaseIterable, Sendable {
    case today
    case list
    case checkIn = "check-in"
    case training
    case body
    case water
    case supplements
    case caffeine
    case coach

    public init?(url: URL) {
        guard url.scheme == "spindle", let host = url.host() else { return nil }
        self.init(rawValue: host)
    }

    public var url: URL? {
        URL(string: "spindle://\(rawValue)")
    }
}

public extension RoutineItemKind {
    /// Where the step is done.
    var link: SpindleLink {
        switch self {
        case .weighIn, .bodyMeasurements: .body
        case .moodEnergyCheckIn: .checkIn
        case .morningSupplements, .eveningSupplements: .supplements
        case .caffeineLog: .caffeine
        case .hydrationTarget: .water
        case .workoutOrMVS: .training
        case .eveningCloseout: .list
        }
    }

    /// The supplements this step stands for.
    var supplementSlots: Set<SupplementTimingSlot> {
        switch self {
        case .morningSupplements: [.morning, .withMeal]
        case .eveningSupplements: [.evening]
        default: []
        }
    }

    /// True when one tap says everything, so no number has to be entered.
    var needsNoInput: Bool {
        switch self {
        case .morningSupplements, .eveningSupplements, .hydrationTarget, .eveningCloseout: true
        default: false
        }
    }
}
