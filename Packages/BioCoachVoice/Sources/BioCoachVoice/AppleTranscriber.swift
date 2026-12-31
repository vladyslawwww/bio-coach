import Foundation
#if compiler(>=6.2)
    import AVFoundation
    import Speech
#endif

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

#if compiler(>=6.2)
    @available(iOS 26, macOS 26, *)
    private enum SpeechAnalysis {
        static func supportedLanguages() async -> [String] {
            let locales = await SpeechTranscriber.supportedLocales + DictationTranscriber.supportedLocales
            return Set(locales.map { $0.identifier(.bcp47) }).sorted()
        }

        /// SpeechTranscriber is more accurate; DictationTranscriber covers more languages.
        static func transcribe(
            _ clip: VoiceClip,
            locale: Locale,
            vocabulary: [String]
        ) async throws -> String {
            if
                SpeechTranscriber.isAvailable,
                let match = await SpeechTranscriber.supportedLocale(equivalentTo: locale)
            {
                let module = SpeechTranscriber(locale: match, preset: .transcription)
                async let result = module.results.reduce(into: "") { $0 += String($1.text.characters) }
                try await analyze(clip, module: module, vocabulary: vocabulary)
                return try await result
            }
            guard let match = await DictationTranscriber.supportedLocale(equivalentTo: locale) else {
                throw VoiceInputError.unsupportedLanguage(locale.identifier(.bcp47))
            }
            let module = DictationTranscriber(locale: match, preset: .longDictation)
            async let result = module.results.reduce(into: "") { $0 += String($1.text.characters) }
            try await analyze(clip, module: module, vocabulary: vocabulary)
            return try await result
        }

        private static func analyze(
            _ clip: VoiceClip,
            module: any SpeechModule,
            vocabulary: [String]
        ) async throws {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
                try await request.downloadAndInstall()
            }
            let analyzer = SpeechAnalyzer(modules: [module])
            let context = AnalysisContext()
            context.contextualStrings[.general] = vocabulary
            try await analyzer.setContext(context)
            guard
                let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module])
            else { throw VoiceInputError.recognizerFailed("no compatible audio format") }
            let buffer = try VoiceResampler.buffer(from: clip, format: format)
            let input = AsyncStream<AnalyzerInput> { continuation in
                continuation.yield(AnalyzerInput(buffer: buffer))
                continuation.finish()
            }
            if let end = try await analyzer.analyzeSequence(input) {
                try await analyzer.finalizeAndFinish(through: end)
            } else {
                await analyzer.cancelAndFinishNow()
            }
        }
    }
#endif
