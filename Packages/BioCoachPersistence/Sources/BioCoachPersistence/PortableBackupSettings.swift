import Foundation

public struct PortablePreference: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case integer, boolean }
    public let kind: Kind
    public let value: String

    public init(kind: Kind, value: String) {
        self.kind = kind
        self.value = value
    }
}

public actor PortableUserSettingsStore {
    private let defaults: UserDefaults

    public init(suiteName: String? = nil) {
        defaults = suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    public static var local: PortableUserSettingsStore {
        PortableUserSettingsStore()
    }

    public func portableValues() -> [(key: String, preference: PortablePreference)] {
        Self.keys.compactMap { key, kind in
            guard defaults.object(forKey: key) != nil else { return nil }
            let value = kind == .boolean
                ? (defaults.bool(forKey: key) ? "true" : "false")
                : "\(defaults.integer(forKey: key))"
            return (key, PortablePreference(kind: kind, value: value))
        }
    }

    public func restore(key: String, value: PortablePreference) throws {
        guard Self.keys.contains(where: { $0.0 == key && $0.1 == value.kind }) else {
            throw PortableBackupError.invalidRecord
        }
        switch value.kind {
        case .boolean:
            guard let bool = Bool(value.value) else { throw PortableBackupError.invalidRecord }
            defaults.set(bool, forKey: key)
        case .integer:
            guard let integer = Int(value.value) else { throw PortableBackupError.invalidRecord }
            defaults.set(integer, forKey: key)
        }
    }

    public func setInteger(_ value: Int, forKey key: String) throws {
        guard Self.keys.contains(where: { $0.0 == key && $0.1 == .integer }) else {
            throw PortableBackupError.invalidRecord
        }
        defaults.set(value, forKey: key)
    }

    public func integer(forKey key: String) -> Int {
        defaults.integer(forKey: key)
    }

    private static let keys: [(String, PortablePreference.Kind)] = [
        ("biocoach.calendar.workdayStartMinute", .integer),
        ("biocoach.calendar.workdayEndMinute", .integer),
        ("biocoach.calendar.conditioningApproved", .boolean),
        ("biocoach.calendar.requestedActivityPriority", .integer),
        ("biocoach.calendar.liftPriority", .integer),
        ("biocoach.calendar.conditioningSessionsPerWeek", .integer),
        ("biocoach.calendar.conditioningDurationMinutes", .integer),
        ("biocoach.recovery.discreetPreview", .boolean),
        ("biocoach.recovery.quietStart", .integer),
        ("biocoach.recovery.quietEnd", .integer),
    ]
}
