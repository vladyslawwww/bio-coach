import BioCoachVoice

/// Settings captured when a recording starts, so later changes cannot discard what was said.
struct VoiceRequest: Equatable {
    let engine: VoiceEngine
    let appleLanguage: String
    let spokenLanguages: [String]
    let vocabulary: [String]
}

/// The recognizer calls the microphone needs, replaceable in tests.
struct VoiceRecognition {
    /// Fails before recording rather than after the user has spoken.
    let prepare: @Sendable (VoiceRequest) async throws -> Void
    let transcribe: @Sendable (VoiceClip, VoiceRequest) async throws -> String

    static func live(packs: VoicePackStore) -> Self {
        let tinyASR = TinyASRTranscriber(packs: packs)
        return Self(
            prepare: { request in
                switch request.engine {
                case .apple: try await AppleTranscriber().prepare(language: request.appleLanguage)
                case .tinyASR where request.spokenLanguages.isEmpty: throw VoiceInputError.noLanguagePack
                case .tinyASR: break
                }
            },
            transcribe: { clip, request in
                switch request.engine {
                case .apple:
                    try await AppleTranscriber().transcribe(
                        clip, language: request.appleLanguage, vocabulary: request.vocabulary
                    )
                case .tinyASR:
                    try await tinyASR.transcribe(
                        clip, languages: request.spokenLanguages, vocabulary: request.vocabulary
                    )
                }
            }
        )
    }
}
