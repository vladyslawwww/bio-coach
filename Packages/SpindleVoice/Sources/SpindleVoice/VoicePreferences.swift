public import Foundation

/// Voice settings. None of these are secrets, so they live in `UserDefaults`.
public struct VoicePreferences {
    private static let engineKey = "voice.engine"
    private static let appleLanguageKey = "voice.apple.language"
    private static let spokenLanguagesKey = "voice.tinyasr.languages"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var engine: VoiceEngine {
        get { defaults.string(forKey: Self.engineKey).flatMap(VoiceEngine.init(rawValue:)) ?? .apple }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Self.engineKey) }
    }

    /// BCP 47 identifier, or empty to follow the device language.
    public var appleLanguage: String {
        get { defaults.string(forKey: Self.appleLanguageKey) ?? "" }
        nonmutating set { defaults.set(newValue, forKey: Self.appleLanguageKey) }
    }

    /// TinyASR codes to recognize. With several, the spoken one is detected per recording.
    public var spokenLanguages: [String] {
        get { defaults.stringArray(forKey: Self.spokenLanguagesKey) ?? [] }
        nonmutating set { defaults.set(newValue, forKey: Self.spokenLanguagesKey) }
    }
}
