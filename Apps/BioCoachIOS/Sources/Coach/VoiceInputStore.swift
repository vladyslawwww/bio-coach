import BioCoachVoice
import Foundation
import Observation

/// Microphone state, engine choice, and language packs for Coach voice input.
@MainActor
@Observable
final class VoiceInputStore {
    enum Phase: Equatable {
        case idle
        case starting
        case recording(since: Date)
        case transcribing
    }

    private(set) var phase = Phase.idle
    var installedPacks: [VoiceLanguagePack] = []
    var downloads: [VoiceLanguagePack.ID: Double] = [:]
    var errorMessage: String?

    var engine: VoiceEngine {
        didSet { preferences.engine = engine }
    }

    var appleLanguage: String {
        didSet { preferences.appleLanguage = appleLanguage }
    }

    var spokenLanguages: [String] {
        didSet { preferences.spokenLanguages = spokenLanguages }
    }

    @ObservationIgnored private let preferences: VoicePreferences
    @ObservationIgnored let packs: VoicePackStore
    @ObservationIgnored private let tinyASR: TinyASRTranscriber
    @ObservationIgnored private let recorder = VoiceRecorder()
    @ObservationIgnored var downloadTasks: [VoiceLanguagePack.ID: Task<Void, Never>] = [:]
    @ObservationIgnored private var limitTask: Task<Void, Never>?
    @ObservationIgnored private var vocabulary: [String] = []
    @ObservationIgnored private var deliver: (String) -> Void = { _ in }

    init(preferences: VoicePreferences = VoicePreferences(), packs: VoicePackStore = VoicePackStore()) {
        self.preferences = preferences
        self.packs = packs
        tinyASR = TinyASRTranscriber(packs: packs)
        engine = preferences.engine
        appleLanguage = preferences.appleLanguage
        spokenLanguages = preferences.spokenLanguages
        Task { await refreshPacks() }
    }

    // MARK: - Recording

    /// Starts recording, or stops and hands the recognized text to the `onText` given at the start.
    func toggle(vocabulary: [String], onText: @escaping (String) -> Void) {
        switch phase {
        case .idle:
            self.vocabulary = vocabulary
            deliver = onText
            Task { await start() }
        case .recording: finish()
        case .starting, .transcribing: break
        }
    }

    /// Stops an active recording and transcribes it. Does nothing otherwise.
    func finish() {
        guard case .recording = phase else { return }
        limitTask?.cancel()
        phase = .transcribing
        Task {
            await perform { try await deliver(transcribe(recorder.stop())) }
            phase = .idle
        }
    }

    private func start() async {
        phase = .starting
        errorMessage = nil
        await perform {
            try checkReadiness()
            try await recorder.start { [weak self] in self?.finish() }
            phase = .recording(since: .now)
            limitTask = Task { [weak self] in
                do {
                    try await Task.sleep(for: .seconds(VoiceRecorder.maximumDuration))
                    self?.finish()
                } catch {
                    // Cancelled because recording already ended.
                }
            }
        }
        if phase == .starting {
            phase = .idle
        }
    }

    /// Fails before recording rather than after the user has spoken.
    private func checkReadiness() throws {
        switch engine {
        case .apple where !AppleTranscriber.isAvailable: throw VoiceInputError.appleRequiresNewerOS
        case .tinyASR where spokenLanguages.isEmpty: throw VoiceInputError.noLanguagePack
        default: break
        }
    }

    private func transcribe(_ clip: VoiceClip) async throws -> String {
        switch engine {
        case .apple:
            try await AppleTranscriber().transcribe(clip, language: appleLanguage, vocabulary: vocabulary)
        case .tinyASR:
            try await tinyASR.transcribe(clip, languages: spokenLanguages, vocabulary: vocabulary)
        }
    }

    func perform(_ operation: () async throws -> Void) async {
        do {
            try await operation()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
