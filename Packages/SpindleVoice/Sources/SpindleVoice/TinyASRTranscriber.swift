import CTinyASR
import Darwin
import Foundation

/// On-device recognition with downloaded TinyASR packs.
public struct TinyASRTranscriber: Sendable {
    private let packs: VoicePackStore
    private let worker = TinyASRWorker()

    public init(packs: VoicePackStore) {
        self.packs = packs
    }

    /// Transcribes in whichever of `languages` is spoken; with one language, detection is skipped.
    public func transcribe(
        _ clip: VoiceClip,
        languages: [String],
        vocabulary: [String] = []
    ) async throws -> String {
        var models: [String: InstalledVoiceModel] = [:]
        for language in languages {
            models[language] = await packs.model(for: language)
        }
        let available = languages.filter { models[$0] != nil }
        guard !available.isEmpty else { throw VoiceInputError.noLanguagePack }
        return try await worker.transcribe(clip, languages: available, models: models, vocabulary: vocabulary)
    }
}

/// Native calls block, so they run on a private queue instead of the shared thread pool.
actor TinyASRWorker {
    private let queue = DispatchSerialQueue(
        label: "io.github.vladyslawwww.spindle.voice.tinyasr",
        qos: .userInitiated
    )

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        queue.asUnownedSerialExecutor()
    }

    func transcribe(
        _ clip: VoiceClip,
        languages: [String],
        models: [String: InstalledVoiceModel],
        vocabulary: [String]
    ) throws -> String {
        guard let first = languages.first, let anyModel = models[first] else {
            throw VoiceInputError.noLanguagePack
        }
        let spoken = languages.count == 1
            ? first
            : try LanguageDetector(files: anyModel).detect(clip, among: languages)
        guard let spoken, let files = models[spoken] else { throw VoiceInputError.noSpeech }

        let recognizer = try TinyASRRecognizer(files: files)
        let padded = Self.padded(clip.samples)
        for beam: UInt32 in [0, 1] {
            // Upstream's default beam search sometimes returns nothing where greedy decoding succeeds.
            let text = try recognizer.recognize(padded, language: spoken, vocabulary: vocabulary, beam: beam)
            if !text.isEmpty {
                return text
            }
        }
        throw VoiceInputError.noSpeech
    }

    /// Speech that starts or ends at the clip boundary can be dropped upstream, so surround it with silence.
    static func padded(_ samples: [Float]) -> [Float] {
        let silence = [Float](repeating: 0, count: Int(VoiceClip.sampleRate * 0.6))
        return silence + samples + silence
    }
}

private func performanceCoreCount() -> UInt32 {
    var count: Int32 = 0
    var size = MemoryLayout<Int32>.size
    guard sysctlbyname("hw.perflevel0.physicalcpu", &count, &size, nil, 0) == 0 else { return 2 }
    return UInt32(max(1, min(count, 4)))
}

private func nativeMessage(_ buffer: [CChar]) -> String {
    String(bytes: buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), encoding: .utf8) ?? "unknown error"
}

/// Owns one loaded TinyASR model.
private final class TinyASRRecognizer {
    private let models: OpaquePointer

    init(files: InstalledVoiceModel) throws {
        var message = [CChar](repeating: 0, count: 512)
        guard
            let models = tinyasr_load_file(
                files.model.path, files.voiceActivity.path, &message, message.count
            )
        else { throw VoiceInputError.recognizerFailed(nativeMessage(message)) }
        tinyasr_set_threads(models, performanceCoreCount())
        self.models = models
    }

    deinit {
        tinyasr_free(models)
    }

    func recognize(
        _ samples: [Float],
        language: String,
        vocabulary: [String],
        beam: UInt32
    ) throws -> String {
        var message = [CChar](repeating: 0, count: 512)
        guard let session = tinyasr_session_new(models, language, nil, beam, 0, &message, message.count)
        else {
            throw VoiceInputError.recognizerFailed(nativeMessage(message))
        }
        defer { tinyasr_session_free(session) }
        if !vocabulary.isEmpty {
            tinyasr_session_set_context(session, vocabulary.joined(separator: " | "), nil, nil, 0)
        }
        var transcript = TinyASRTranscript()
        // Returned JSON is only valid until the next call, so each result is applied immediately.
        try transcript
            .apply(tinyasr_session_push(session, samples, samples.count).map { String(cString: $0) })
        try transcript.apply(tinyasr_session_finish(session).map { String(cString: $0) })
        return transcript.text
    }
}

private final class LanguageDetector {
    private let model: OpaquePointer

    init(files: InstalledVoiceModel) throws {
        let weights = try [UInt8](Data(contentsOf: files.languageDetector, options: .mappedIfSafe))
        guard let model = tinylid_load(weights, weights.count) else {
            throw VoiceInputError.recognizerFailed("the language detector could not be loaded")
        }
        self.model = model
        let voiceActivity = try [UInt8](Data(contentsOf: files.voiceActivity, options: .mappedIfSafe))
        guard tinylid_set_vad(model, voiceActivity, voiceActivity.count) == 0 else {
            throw VoiceInputError.recognizerFailed("the speech detector could not be loaded")
        }
        tinylid_set_threads(model, performanceCoreCount())
    }

    deinit {
        tinylid_free(model)
    }

    /// Returns nil when the clip has no speech.
    func detect(_ clip: VoiceClip, among languages: [String]) throws -> String? {
        var code = [CChar](repeating: 0, count: 32)
        let status = tinylid_detect(
            model, clip.samples, clip.samples.count, languages.joined(separator: ","), &code, code.count, nil
        )
        guard status >= 0 else { throw VoiceInputError.recognizerFailed("language detection failed") }
        guard status == 1 else { return nil }
        let detected = nativeMessage(code)
        return languages.first { $0.caseInsensitiveCompare(detected) == .orderedSame }
    }
}
