import Foundation

/// On-device recognition with Apple's Speech framework.
public struct AppleTranscriber: Sendable {
    public init() {}

    public static var isAvailable: Bool {
        #if compiler(>=6.2)
            if #available(iOS 26, macOS 26, *) {
                return true
            }
        #endif
        return false
    }

    /// BCP 47 identifiers Apple can transcribe on this device.
    public static func supportedLanguages() async -> [String] {
        #if compiler(>=6.2)
            if #available(iOS 26, macOS 26, *) {
                return await SpeechAnalysis.supportedLanguages()
            }
        #endif
        return []
    }

    /// Checks that `language` is supported and downloads its speech assets if they are missing.
    public func prepare(language: String) async throws {
        #if compiler(>=6.2)
            if #available(iOS 26, macOS 26, *) {
                let locale = language.isEmpty ? Locale.current : Locale(identifier: language)
                return try await SpeechAnalysis.recognizer(for: locale).installAssets()
            }
        #endif
        throw VoiceInputError.appleRequiresNewerOS
    }

    /// Transcribes in `language`, or the device language when it is empty.
    public func transcribe(
        _ clip: VoiceClip,
        language: String,
        vocabulary: [String] = []
    ) async throws -> String {
        #if compiler(>=6.2)
            if #available(iOS 26, macOS 26, *) {
                let locale = language.isEmpty ? Locale.current : Locale(identifier: language)
                let text = try await SpeechAnalysis.transcribe(clip, locale: locale, vocabulary: vocabulary)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { throw VoiceInputError.noSpeech }
                return text
            }
        #endif
        throw VoiceInputError.appleRequiresNewerOS
    }
}
