#if compiler(>=6.2)
    import AVFoundation
    import Foundation
    import Speech

    /// Apple's Speech framework API, which needs the iOS 26 SDK.
    @available(iOS 26, macOS 26, *)
    enum SpeechAnalysis {
        static func supportedLanguages() async -> [String] {
            let locales = await SpeechTranscriber.supportedLocales + DictationTranscriber.supportedLocales
            return Set(locales.map { $0.identifier(.bcp47) }).sorted()
        }

        enum Recognizer {
            case speech(SpeechTranscriber)
            case dictation(DictationTranscriber)

            var module: any SpeechModule {
                switch self {
                case let .speech(module): module
                case let .dictation(module): module
                }
            }

            func installAssets() async throws {
                if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
                    try await request.downloadAndInstall()
                }
            }
        }

        /// SpeechTranscriber is more accurate; DictationTranscriber covers more languages.
        static func recognizer(for locale: Locale) async throws -> Recognizer {
            if
                SpeechTranscriber.isAvailable,
                let match = await SpeechTranscriber.supportedLocale(equivalentTo: locale)
            {
                return .speech(SpeechTranscriber(locale: match, preset: .transcription))
            }
            guard let match = await DictationTranscriber.supportedLocale(equivalentTo: locale) else {
                throw VoiceInputError.unsupportedLanguage(locale.identifier(.bcp47))
            }
            return .dictation(DictationTranscriber(locale: match, preset: .longDictation))
        }

        static func transcribe(
            _ clip: VoiceClip,
            locale: Locale,
            vocabulary: [String]
        ) async throws -> String {
            let recognizer = try await recognizer(for: locale)
            // Usually a no-op after `prepare`; the system can evict assets in between.
            try await recognizer.installAssets()
            switch recognizer {
            case let .speech(module):
                async let result = module.results.reduce(into: "") { $0 += String($1.text.characters) }
                try await analyze(clip, module: module, vocabulary: vocabulary)
                return try await result
            case let .dictation(module):
                async let result = module.results.reduce(into: "") { $0 += String($1.text.characters) }
                try await analyze(clip, module: module, vocabulary: vocabulary)
                return try await result
            }
        }

        private static func analyze(
            _ clip: VoiceClip,
            module: any SpeechModule,
            vocabulary: [String]
        ) async throws {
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
