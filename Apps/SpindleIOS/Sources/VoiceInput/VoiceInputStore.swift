import Foundation
import Observation
import SpindleVoice

/// Microphone state, engine choice, and language packs for Clew voice input.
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
    /// What was understood so far. Apple Speech only: it reads a clip in a fraction of a second.
    var liveText = ""
    var installedPacks: [VoiceLanguagePack] = []
    var downloads: [VoiceLanguagePack.ID: Double] = [:]
    private(set) var appleLanguages: [String] = []
    var errorMessage: String?

    var engine: VoiceEngine {
        didSet {
            preferences.engine = engine
            errorMessage = nil
        }
    }

    var appleLanguage: String {
        didSet { preferences.appleLanguage = appleLanguage }
    }

    var spokenLanguages: [String] {
        didSet { preferences.spokenLanguages = spokenLanguages }
    }

    @ObservationIgnored private let preferences: VoicePreferences
    @ObservationIgnored let packs: VoicePackStore
    @ObservationIgnored let recognition: VoiceRecognition
    @ObservationIgnored let recorder: any VoiceRecording
    @ObservationIgnored var downloadTasks: [VoiceLanguagePack.ID: Task<Bool, Never>] = [:]
    /// The latest start or transcription.
    @ObservationIgnored private(set) var work: Task<Void, Never>?
    @ObservationIgnored private var limitTask: Task<Void, Never>?
    @ObservationIgnored private var liveTask: Task<Void, Never>?
    @ObservationIgnored let liveInterval: Duration
    @ObservationIgnored private var active: VoiceRequest?
    @ObservationIgnored private var deliver: (String) -> Void = { _ in }

    init(
        preferences: VoicePreferences = VoicePreferences(),
        packs: VoicePackStore = VoicePackStore(),
        recorder: any VoiceRecording = VoiceRecorder(),
        recognition: VoiceRecognition? = nil,
        liveInterval: Duration = .milliseconds(700)
    ) {
        self.preferences = preferences
        self.packs = packs
        self.recorder = recorder
        self.liveInterval = liveInterval
        self.recognition = recognition ?? .live(packs: packs)
        engine = preferences.engine
        appleLanguage = preferences.appleLanguage
        spokenLanguages = preferences.spokenLanguages
        Task { await refreshPacks() }
    }

    // MARK: - Recording

    var needsMicrophoneAccess: Bool {
        errorMessage == VoiceInputError.microphoneDenied.localizedDescription
    }

    /// Starts recording, or stops and hands the recognized text to the `onText` given at the start.
    func toggle(vocabulary: [String], onText: @escaping (String) -> Void) {
        guard phase == .idle else { return finish() }
        let request = VoiceRequest(
            engine: engine,
            appleLanguage: appleLanguage,
            spokenLanguages: spokenLanguages,
            vocabulary: vocabulary
        )
        active = request
        deliver = onText
        errorMessage = nil
        phase = .starting
        work = Task { await start(request) }
    }

    /// Cancels a start, or stops an active recording and transcribes it. Does nothing otherwise.
    func finish() {
        if phase == .starting {
            work?.cancel()
            phase = .idle
        }
        guard case .recording = phase, let request = active else { return }
        limitTask?.cancel()
        liveTask?.cancel()
        phase = .transcribing
        work = Task {
            await perform { try await deliver(recognition.transcribe(recorder.stop(), request)) }
            liveText = ""
            phase = .idle
        }
    }

    private func start(_ request: VoiceRequest) async {
        await perform {
            try await recognition.prepare(request)
            try Task.checkCancellation()
            try await recorder.start { [weak self] in self?.finish() }
            phase = .recording(since: .now)
            if request.engine == .apple {
                liveTask = Task { await showLiveText(request) }
            }
            limitTask = Task { [weak self] in
                do {
                    try await Task.sleep(for: .seconds(VoiceRecorder.maximumDuration))
                    self?.finish()
                } catch {
                    // Cancelled because recording already ended.
                }
            }
        }
        // A cancelled start already returned to idle, and a newer one may be running.
        if !Task.isCancelled, phase == .starting {
            phase = .idle
        }
    }

    func loadAppleLanguages() async {
        appleLanguages = await AppleTranscriber.supportedLanguages()
    }

    func perform(_ operation: () async throws -> Void) async {
        do {
            try await operation()
        } catch {
            if !Task.isCancelled {
                errorMessage = error.localizedDescription
            }
        }
    }
}
