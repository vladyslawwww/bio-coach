import Foundation
import SpindleDomain

/// Patterns the user does not want to hear about again. Clew can still read them.
@MainActor
enum HiddenPatterns {
    /// A launch scenario starts clean every time and leaves no trace.
    private static let defaults: UserDefaults = {
        let scenarioSuite = "spindle.scenario"
        guard AppLaunchScenario.current() != nil, let suite = UserDefaults(suiteName: scenarioSuite) else {
            return .standard
        }
        suite.removePersistentDomain(forName: scenarioSuite)
        return suite
    }()

    private static let key = "clew.patterns.hidden"
    private static let announcedKey = "clew.patterns.announced"

    static var ids: [String] {
        get { defaults.stringArray(forKey: key) ?? [] }
        set { defaults.set(Array(Set(newValue)).sorted(), forKey: key) }
    }

    /// The strongest pattern no notification has told the user about yet.
    static func unannounced(in found: [CorrelationFinding]) -> CorrelationFinding? {
        let known = Set(ids + (defaults.stringArray(forKey: announcedKey) ?? []))
        return found.first { !known.contains($0.id) }
    }

    static func markAnnounced(_ finding: CorrelationFinding) {
        let announced = defaults.stringArray(forKey: announcedKey) ?? []
        defaults.set(announced + [finding.id], forKey: announcedKey)
    }
}
