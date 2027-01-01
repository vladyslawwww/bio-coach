/// Which colours someone wants around them.
public enum SkyLook: String, CaseIterable, Codable, Identifiable, Sendable {
    /// Follows the sun where they are.
    case day
    case dark, light
    /// The same as the rest of the device.
    case system

    public var id: Self {
        self
    }

    public var title: String {
        switch self {
        case .day: "Follows the day"
        case .dark: "Always dark"
        case .light: "Always light"
        case .system: "Match iPhone"
        }
    }

    /// `nil` lets the sun decide.
    public func keepsDark(isSystemDark: Bool) -> Bool? {
        switch self {
        case .day: nil
        case .dark: true
        case .light: false
        case .system: isSystemDark
        }
    }
}
