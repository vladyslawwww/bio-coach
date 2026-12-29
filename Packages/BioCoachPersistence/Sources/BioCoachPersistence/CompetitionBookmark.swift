public import Foundation

/// Device-local bookmark into the public archive. No identity or workout is saved.
@MainActor
public struct CompetitionBookmark {
    public static let key = "analytics.openipf.resultReference"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var reference: String? {
        defaults.string(forKey: Self.key)
    }

    public func replace(_ next: String?, ifCurrent expected: String?) -> Bool {
        guard reference == expected else { return false }
        if let next {
            defaults.set(next, forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
        return true
    }
}
